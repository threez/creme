require "file_utils"
require "../../../../spec_helper"

# A stand-in for gh: what it does depends on its arguments; it shows whether GITHUB_TOKEN reached it and what it read.
private FAKE_GH = <<-'SH'
  #!/bin/sh
  case "$1" in
    json) printf '{"args":"%s","token":"%s"}\n' "$*" "${GITHUB_TOKEN-unset}" ;;
    text) echo "  plain text  " ;;
    empty) exit 0 ;;
    where) printf '{"dir":"%s","extra":"%s"}\n' "$(basename "$PWD")" "$EXTRA" ;;
    auth) echo "To get started with GitHub CLI, please run:  gh auth login" >&2; exit 4 ;;
    rate) echo "HTTP 403: API rate limit exceeded for user ID 1." >&2; exit 1 ;;
    gone) echo "GraphQL: Could not resolve to a PullRequest with the number of 9." >&2; exit 1 ;;
    deny) echo "HTTP 403: Resource not accessible by integration" >&2; exit 1 ;;
    bad) echo "HTTP 422: Validation Failed" >&2; exit 1 ;;
    odd) echo "something broke" >&2; exit 1 ;;
    deep) echo "HTTP 401: Bad credentials" >&2; echo "giving up" >&2; exit 1 ;;
    number) echo "1e5" ;;
    slow) sleep 5 ;;
    api)
      case "$*" in
        *objects*--paginate*) echo '[{"total":1},{"total":2}]' ;;
        *nulls*) echo '{"head":{"sha":null},"labels":{}}' ;;
        *--paginate*) echo '[[{"n":1},{"n":2}],[{"n":3}],[]]' ;;
        *--input*) printf '{"method":"%s","body":%s}\n' "$4" "$(cat)" ;;
        *) echo '{"login":"me"}' ;;
      esac ;;
  esac
  SH

private GH_DIRS = [] of String

private def gh_path : String
  dir = File.tempname("gh-spec")
  Dir.mkdir(dir)
  GH_DIRS << dir
  path = File.join(dir, "gh")
  File.write(path, FAKE_GH)
  File.chmod(path, 0o755)
  path
end

private def hw(path : String, src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, <<-SCM).write_string
    (import (scheme base) (creme github gh))
    (define g (make-gh 'path #{Creme::SchemeStr.new(path).write_string} 'timeout 2))
    (define (kind thunk) (guard (e ((gh-error? e) (list (gh-error-kind e) (error-object-message e)))) (thunk)))
    #{src}
    SCM
end

describe "(creme github gh)" do
  after_all { GH_DIRS.each { |dir| FileUtils.rm_rf(dir) } }

  it "gives JSON as data, text as text, nothing as #f, without the environment's token" do
    path = gh_path
    saved = ENV["GITHUB_TOKEN"]?
    ENV["GITHUB_TOKEN"] = "tok"
    begin
      hw(path, %((gh-run g '("json" "x")))).should eq(%(((args . "json x") (token . "unset"))))
      hw(path, %((gh-run (make-gh 'path #{Creme::SchemeStr.new(path).write_string} 'keyring #f) '("json"))))
        .should eq(%(((args . "json") (token . "tok"))))
    ensure
      saved ? (ENV["GITHUB_TOKEN"] = saved) : ENV.delete("GITHUB_TOKEN")
    end
    hw(path, %((gh-run g '("text")))).should eq(%("plain text"))
    hw(path, %((gh-run g '("empty")))).should eq("#f")
    hw(path, %((kind (lambda () (gh-json g '("text")))))).should eq(%((parse "gh text returned no JSON")))
  end

  it "names each kind of failure" do
    path = gh_path
    {
      "auth" => %((auth "To get started with GitHub CLI, please run:  gh auth login")),
      "rate" => %((rate-limited "HTTP 403: API rate limit exceeded for user ID 1.")),
      "gone" => %((not-found "GraphQL: Could not resolve to a PullRequest with the number of 9.")),
      "deny" => %((forbidden "HTTP 403: Resource not accessible by integration")),
      "bad"  => %((invalid "HTTP 422: Validation Failed")),
      "odd"  => %((failed "something broke")),
      "slow" => %((timeout "gh slow timed out after 1s")),
    }.each do |arg, expected|
      hw(path, %((kind (lambda () (gh-run g '("#{arg}") 'timeout 1))))).should eq(expected)
    end
    hw("/nonexistent/gh", %((kind (lambda () (gh-run g '("json")))))).should eq(%((missing "gh not found at /nonexistent/gh")))
  end

  it "gives text as text when asked, refuses nothing when asked, and keeps all gh printed" do
    path = gh_path
    hw(path, %((list (gh-run g '("number")) (gh-run g '("number") 'text #t) (gh-run g '("empty") 'text #t)))).should eq(%((100000.0 "1e5" #f)))
    hw(path, %((kind (lambda () (gh-json g '("empty") 'empty-ok #f))))).should eq(%((parse "gh empty returned nothing")))
    hw(path, %((guard (e ((gh-error? e) (list (gh-error-kind e) (error-object-message e) (gh-error-output e)))) (gh-run g '("deep")))))
      .should eq(%((auth "giving up" "HTTP 401: Bad credentials\\ngiving up")))
  end

  it "runs in a directory and with more environment when asked" do
    path = gh_path
    dir = File.tempname("gh-work")
    Dir.mkdir(dir)
    begin
      hw(path, %((gh-json g '("where") 'chdir "#{dir}" 'env '(("EXTRA" . "x")))))
        .should eq(%(((dir . "#{File.basename(dir)}") (extra . "x"))))
      hw(path, %((guard (e ((gh-error? e) 'gh-error) (#t 'other)) (gh-json g '("where") 'chdir "#{dir}/none"))))
        .should eq("other")
    ensure
      Dir.delete(dir)
    end
  end

  it "calls the API with a body and follows pages" do
    path = gh_path
    hw(path, %((gh-api g "user"))).should eq(%(((login . "me"))))
    hw(path, %((gh-api g "repos/o/r/pulls/1/reviews" 'method "POST" 'input '((event . "COMMENT") (body . "ok")))))
      .should eq(%(((method . "POST") (body (event . "COMMENT") (body . "ok")))))
    hw(path, %((gh-api g "repos/o/r/pulls/1/files" 'paginate #t))).should eq(%((((n . 1)) ((n . 2)) ((n . 3)))))
    hw(path, %((gh-api g "objects" 'paginate #t))).should eq(%((((total . 1)) ((total . 2)))))
    hw(path, %((let ((d (gh-api g "nulls" 'exact #t))) (list (eof-object? (cdr (assq 'sha (cdr (assq 'head d))))) (gh-api g "nulls")))))
      .should eq(%((#t ((head (sha . #f)) (labels)))))
  end

  it "runs several at once, each its data or its error" do
    path = gh_path
    hw(path, %((map (lambda (r) (if (gh-error? r) (gh-error-kind r) r)) (gh-run-all g '(("text") ("rate") ("empty")) 'workers 2))))
      .should eq(%(("plain text" rate-limited #f)))
  end
end
