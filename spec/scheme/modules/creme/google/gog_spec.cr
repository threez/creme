require "file_utils"
require "../../../../spec_helper"

# A stand-in for gog: what it does depends on its first argument; it prints its arguments and the variables
# gog-write sets, so the spec can see how it was run.
private FAKE_GOG = <<-'SH'
  #!/bin/sh
  case "$1" in
    ok) printf '{"args":"%s","account":"%s"}\n' "$*" "$GOG_ACCOUNT_SEEN" ;;
    empty) exit 0 ;;
    junk) echo "not json" ;;
    apierr) echo '{"error":{"code":403,"message":"Gmail API has not been used in project 1"}}' ;;
    emptyerr) echo '{"error":{}}' ;;
    texterr) echo '{"error":"quota exceeded"}' ;;
    nullerr) echo '{"error":null,"ok":1}' ;;
    auth) [ "$2" = "list" ] && { echo '{"accounts":[{"email":"a@x.de","scopes":["https://www.googleapis.com/auth/chat.messages"]},{"email":"B@x.de","scopes":["https://www.googleapis.com/auth/gmail.modify"]}]}'; exit 0; }
          echo "some detail" >&2; echo "invalid_grant: token expired or revoked" >&2; exit 4 ;;
    rate) echo "googleapi: Error 429: rateLimitExceeded" >&2; exit 1 ;;
    gone) echo "Error 404: Requested entity was not found." >&2; exit 1 ;;
    deny) echo "Error 403: The caller does not have permission" >&2; exit 1 ;;
    odd) echo "something broke" >&2; exit 1 ;;
    deep) echo "oauth2: invalid_grant" >&2; echo "giving up" >&2; exit 1 ;;
    bad) echo "Error 400: invalid argument" >&2; exit 1 ;;
    slow) sleep 5 ;;
    write) printf '{"ro":"%s","exact":"%s","nosend":"%s","args":"%s"}\n' "${GOG_READONLY-unset}" "$GOG_ENABLE_COMMANDS_EXACT" "${GOG_GMAIL_NO_SEND-unset}" "$*" ;;
    big) head -c 5000 /dev/zero | tr '\0' 'x' ;;
    small) printf 'hello' ;;
    plain) echo "Message sent to spaces/AAA" ;;
    out) printf 'file-by-gog' > "$3" ;;
    outjson) printf 'file-by-gog' > "$3"; shift 3; printf '{"saved":true,"flags":"%s"}\n' "$*" ;;
  esac
  SH

private GOG_DIRS = [] of String

private def gog_env : {String, String}
  dir = File.tempname("gog-spec")
  Dir.mkdir(dir)
  GOG_DIRS << dir
  path = File.join(dir, "gog")
  File.write(path, FAKE_GOG)
  File.chmod(path, 0o755)
  {dir, path}
end

private def gw(path : String, src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, <<-SCM).write_string
    (import (scheme base) (creme google gog))
    (define g (make-gog 'path #{Creme::SchemeStr.new(path).write_string} 'timeout 2))
    (define (kind thunk) (guard (e ((gog-error? e) (list (gog-error-kind e) (error-object-message e)))) (thunk)))
    #{src}
    SCM
end

describe "(creme google gog)" do
  after_all { GOG_DIRS.each { |dir| FileUtils.rm_rf(dir) } }

  it "reads JSON with the read-only flags and the account" do
    _, path = gog_env
    gw(path, %((gog-read g '("ok" "x")))).should eq(%(((args . "ok x --json --readonly --gmail-no-send --no-input --color=never") (account . ""))))
    gw(path, %((gog-read (make-gog 'path #{Creme::SchemeStr.new(path).write_string} 'account "me@x.de") '("ok"))))
      .should eq(%(((args . "ok --json --readonly --gmail-no-send --no-input --color=never --account me@x.de") (account . ""))))
    gw(path, %((gog-read g '("empty")))).should eq("#f")
  end

  it "names each kind of failure" do
    _, path = gog_env
    {
      "junk"   => %((parse "gog junk returned no JSON")),
      "apierr" => %((setup "Gmail API has not been used in project 1")),
      "auth"   => %((auth "invalid_grant: token expired or revoked")),
      "rate"   => %((rate-limited "googleapi: Error 429: rateLimitExceeded")),
      "gone"   => %((not-found "Error 404: Requested entity was not found.")),
      "deny"   => %((forbidden "Error 403: The caller does not have permission")),
      "odd"    => %((transient "something broke")),
      "slow"   => %((timeout "gog slow timed out after 1s")),
    }.each do |arg, expected|
      gw(path, %((kind (lambda () (gog-read g '("#{arg}") 'timeout 1))))).should eq(expected)
    end
    gw("/nonexistent/gog", %((kind (lambda () (gog-read g '("ok")))))).should eq(%((missing "gog not found at /nonexistent/gog")))
  end

  it "fails on any error member gog prints that is not null, and keeps gog's exit code and the API's error code" do
    _, path = gog_env
    gw(path, <<-SCM).should eq(%(((transient "gog error") (rate-limited "quota exceeded") (((error . #f) (ok . 1))) (setup 0 403) (auth 4 #f) (timeout #f #f))))
      (define (codes thunk) (guard (e ((gog-error? e) (list (gog-error-kind e) (gog-error-exit e) (gog-error-code e)))) (thunk)))
      (list (kind (lambda () (gog-read g '("emptyerr"))))
            (kind (lambda () (gog-read g '("texterr"))))
            (list (gog-read g '("nullerr")))
            (codes (lambda () (gog-read g '("apierr"))))
            (codes (lambda () (gog-read g '("auth"))))
            (codes (lambda () (gog-read g '("slow") 'timeout 1))))
      SCM
  end

  it "reads several at once, each its data or its error" do
    _, path = gog_env
    gw(path, %((map (lambda (r) (if (gog-error? r) (gog-error-kind r) (and r 'data))) (gog-read-all g '(("ok") ("rate") ("empty") ("ok")) 'workers 2))))
      .should eq("(data rate-limited #f data)")
  end

  it "writes with exactly the allowed commands, Gmail sending off unless asked" do
    _, path = gog_env
    gw(path, %((gog-write g '("write" "a") 'allow "chat.messages.create")))
      .should eq(%(((ro . "unset") (exact . "chat.messages.create") (nosend . "1") (args . "write a --json --no-input --color=never --enable-commands-exact=chat.messages.create --gmail-no-send"))))
    gw(path, %((list (gog-write g '("plain") 'allow "x") (gog-write g '("empty") 'allow "x"))))
      .should eq(%(("Message sent to spaces/AAA" #f)))
    gw(path, %((gog-write g '("write") 'allow "gmail.send" 'gmail-send #t)))
      .should eq(%(((ro . "unset") (exact . "gmail.send") (nosend . "unset") (args . "write --json --no-input --color=never --enable-commands-exact=gmail.send"))))
    {
      "bad"  => %((invalid "Error 400: invalid argument")),
      "odd"  => %((unknown-outcome "something broke")),
      "deny" => %((forbidden "Error 403: The caller does not have permission")),
      "slow" => %((unknown-outcome "gog slow timed out after 1s")),
    }.each do |arg, expected|
      gw(path, %((kind (lambda () (gog-write g '("#{arg}") 'allow "x" 'timeout 1))))).should eq(expected)
    end
  end

  it "downloads to a file, with a cap" do
    dir, path = gog_env
    dest = File.join(dir, "file")
    d = Creme::SchemeStr.new(dest).write_string
    gw(path, %((gog-download g '("small") #{d} 'stdout #t 'max-bytes 100))).should eq("#t")
    File.read(dest).should eq("hello")
    gw(path, %((kind (lambda () (gog-download g '("big") #{d} 'stdout #t 'max-bytes 100))))).should eq(%((too-large "larger than 100 bytes")))
    gw(path, %((gog-download g (list "out" "--out" #{d}) #{d} 'max-bytes 100))).should eq("#t")
    File.read(dest).should eq("file-by-gog")
    gw(path, %((kind (lambda () (gog-download g (list "out" "--out" #{d}) #{d} 'max-bytes 5))))).should eq(%((too-large "larger than 5 bytes")))
    gw(path, %((kind (lambda () (gog-read g '("deep")))))).should eq(%((auth "giving up")))
    gw(path, %((guard (e ((gog-error? e) (gog-error-output e))) (gog-read g '("deep"))))).should eq(%("oauth2: invalid_grant\\ngiving up"))
    gw(path, %((list (gog-read g '("empty")) (kind (lambda () (gog-read g '("empty") 'empty-ok #f)))))).should eq(%((#f (parse "gog empty returned nothing"))))
    gw(path, %((gog-download g (list "outjson" "--out" #{d}) #{d} 'json #t)))
      .should eq(%(((saved . #t) (flags . "--json --readonly --gmail-no-send --no-input --color=never"))))
    gw(path, %((kind (lambda () (gog-download g '("odd") #{d} 'json #t))))).should eq(%((transient "something broke")))
  end

  it "finds the login with a scope, and retries what was rate-limited" do
    _, path = gog_env
    gw(path, %((call-with-values (lambda () (gog-account-with g "/auth/gmail.")) list))).should eq(%(("B@x.de" #t)))
    gw(path, %((call-with-values (lambda () (gog-account-with g "/auth/gmail." "a@x.de")) list))).should eq(%(("a@x.de" #f)))
    gw(path, %((call-with-values (lambda () (gog-account-with g "/auth/drive")) list))).should eq(%(("a@x.de" #f)))
    gw(path, <<-SCM).should eq("(3 rate-limited)")
      (let ((n 0))
        (list (begin (kind (lambda () (gog-retry (lambda () (set! n (+ n 1)) (gog-read g '("rate"))) 'wait 0))) n)
              (car (kind (lambda () (gog-retry (lambda () (gog-read g '("rate"))) 'tries 1))))))
      SCM
    gw(path, <<-SCM).should eq("(2 (0))")
      (let ((n 0) (waits '()))
        (kind (lambda () (gog-retry (lambda () (set! n (+ n 1)) (gog-read g '("odd")))
                                    'wait (lambda (try) (set! waits (cons (- try 1) waits)) (- try 1)) 'tries 2
                                    'when (lambda (e) (eq? (gog-error-kind e) 'transient)))))
        (list n waits))
      SCM
  end

  it "writes several at once, each its output or its error, in order" do
    _, path = gog_env
    gw(path, <<-SCM).should eq(%(("chat.messages.create" (rate-limited "googleapi: Error 429: rateLimitExceeded") #f "Message sent to spaces/AAA")))
      (map (lambda (r) (cond ((gog-error? r) (list (gog-error-kind r) (error-object-message r)))
                             ((pair? r) (cdr (assq 'exact r)))
                             (else r)))
           (gog-write-all g '(("write") ("rate") ("empty") ("plain")) 'allow "chat.messages.create" 'workers 2))
      SCM
  end
end
