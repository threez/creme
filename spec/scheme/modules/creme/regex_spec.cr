require "../../../spec_helper"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (creme regex)) #{src}").write_string
end

private def run(src : String) : Creme::SchemeValue
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (creme regex)) #{src}")
end

describe "regex module" do
  it "matches and reports matches?" do
    w(%((regexp-matches? (regexp "[0-9]+") "abc123"))).should eq("#t")
    w(%((regexp-matches? (regexp "[0-9]+") "abc"))).should eq("#f")
  end

  it "returns capture groups on search, #f otherwise" do
    w(%((regexp-search (regexp "([a-z]+)([0-9]+)") "abc123"))).should eq(%(("abc123" "abc" "123")))
    w(%((regexp-search (regexp "[0-9]+") "abc"))).should eq("#f")
  end

  it "gives where a match is, by character, from a start index" do
    w(%((regexp-match-positions (regexp "(b+)(x)?") "äabbc"))).should eq(%(((2 . 4) (2 . 4) #f)))
    w(%((regexp-match-positions (regexp "b") "abab" 2))).should eq(%(((3 . 4))))
    w(%((regexp-match-positions (regexp "z") "abc"))).should eq("#f")
    w(%((regexp-match-positions (regexp "(?m)^b") "a\nb"))).should eq(%(((2 . 3))))
  end

  it "steps through a long string from match to match without checking its UTF-8 again each time" do
    started = Time.instant
    w(<<-SCM).should eq("40000")
      (import (scheme base))
      (define s (let ((p (open-output-string)))
                  (let loop ((i 0)) (when (< i 40000) (write-string "<b>text " p) (loop (+ i 1))))
                  (get-output-string p)))
      (define rx (regexp "\\\\G<[a-z]+>"))
      (let loop ((i 0) (n 0))
        (let ((m (regexp-match-positions rx s i)))
          (if m (loop (+ (cdar m) 5) (+ n 1)) n)))
      SCM
    (Time.instant - started).should be < 5.seconds
  end

  it "extracts all matches" do
    w(%((regexp-extract (regexp "[0-9]+") "a1b22c333"))).should eq(%((("1") ("22") ("333"))))
  end

  it "replaces first and all matches" do
    w(%((regexp-replace (regexp "[0-9]+") "X" "a1b2"))).should eq(%("aXb2"))
    w(%((regexp-replace-all (regexp "[0-9]+") "X" "a1b2"))).should eq(%("aXbX"))
  end

  it "splits on a pattern" do
    w(%((regexp-split (regexp ",[ ]*") "a, b,c"))).should eq(%(("a" "b" "c")))
  end

  it "raises on an invalid pattern" do
    expect_raises(Creme::SchemeRuntimeError, /regexp: invalid pattern/) do
      run("(regexp \"(\")")
    end
  end

  it "matches a repeated group over megabytes of input, where PCRE's JIT runs out of stack" do
    w(<<-SCM).should eq("(#t 1)")
      (import (scheme base))
      (list (regexp-matches? (regexp "^(?:[A-Z]{4})*\\\\z") (make-string 4000000 #\\A))
            (string-length (regexp-replace-all (regexp "(?:[A-Z]{4})+") (make-string 4000000 #\\A) "x")))
      SCM
  end

  it "raises a PCRE match error as a Scheme error that guard catches" do
    w(<<-'SCM').should eq(%("Regex match error: match limit exceeded"))
      (import (scheme base))
      (guard (e ((error-object? e) (error-object-message e)))
        (regexp-matches? (regexp "^(a|aa)+$") (string-append (make-string 5000 #\a) "b")))
      SCM
  end
end
