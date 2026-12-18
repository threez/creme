require "../../../spec_helper"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (creme string)) #{src}").write_string
end

private def run(src : String) : Creme::SchemeValue
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (creme string)) #{src}")
end

describe "string module" do
  it "upcases, downcases, trims, reverses" do
    w(%((string-upcase "abc"))).should eq(%("ABC"))
    w(%((string-downcase "ABC"))).should eq(%("abc"))
    w(%((string-trim "  hi  "))).should eq(%("hi"))
    w(%((string-reverse "abc"))).should eq(%("cba"))
  end

  it "splits and joins" do
    w(%((string-split "a,b,c" ","))).should eq(%(("a" "b" "c")))
    w(%((string-join (list "a" "b" "c") "-"))).should eq(%("a-b-c"))
  end

  it "checks contains?/prefix?/suffix?/index-of" do
    w(%((string-contains? "hello" "ell"))).should eq("#t")
    w(%((string-prefix? "hello" "he"))).should eq("#t")
    w(%((string-suffix? "hello" "lo"))).should eq("#t")
    w(%((string-index-of "hello" "l"))).should eq("2")
    w(%((string-index-of "hello" "z"))).should eq("#f")
    w(%((list (string-index-of "abcabc" "bc" 2) (string-index-of "abcabc" "bc" 5) (string-index-of "abc" "" 3)))).should eq("(4 #f 3)")
    w(%((list (string-index-of "äöüäöü" "ü" 3) (string-index-of "grüße grüße" "ß" 4)))).should eq("(5 9)")
    expect_raises(Creme::SchemeRuntimeError, /out of range/) { w(%((string-index-of "abc" "a" 4))) }
  end

  it "explodes into chars via base string->list, repeats, and pads" do
    w(%((string->list "ab"))).should eq("(#\\a #\\b)")
    w(%((string-repeat "ab" 3))).should eq(%("ababab"))
    w(%((string-pad "7" 3 "0"))).should eq(%("007"))
    w(%((string-pad-right "7" 3 "0"))).should eq(%("700"))
  end

  it "raises on non-string arguments" do
    expect_raises(Creme::SchemeRuntimeError, /string-upcase: expected string/) do
      run("(string-upcase 5)")
    end
  end

  it "translates every occurrence of each aliased char in one pass" do
    w(%q((string-translate "a&b<c>d" (list (cons #\& "&amp;") (cons #\< "&lt;") (cons #\> "&gt;")))))
      .should eq(%("a&amp;b&lt;c&gt;d"))
  end

  it "leaves a string with no matching characters unchanged" do
    w(%q((string-translate "hello" (list (cons #\& "&amp;"))))).should eq(%("hello"))
  end

  it "returns the empty string for empty input" do
    w(%q((string-translate "" (list (cons #\& "&amp;"))))).should eq(%(""))
  end

  it "raises on a malformed pairs alist" do
    expect_raises(Creme::SchemeRuntimeError, /string-translate: expected an alist/) do
      run(%q((string-translate "x" (list (cons "&" "&amp;")))))
    end
  end
end

private def ws(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (creme string)) #{src}").write_string
end

describe "(creme string) string-take, string-take-right, string-lines" do
  it "takes at most n characters from either end" do
    ws(%((list (string-take "héllo" 2) (string-take "hé" 5) (string-take "abc" 0)))).should eq(%(("hé" "hé" "")))
    ws(%((list (string-take-right "héllo" 3) (string-take-right "ab" 5) (string-take-right "abc" 0)))).should eq(%(("llo" "ab" "")))
    expect_raises(Creme::SchemeError, /non-negative/) { ws(%((string-take "abc" -1))) }
  end

  it "splits lines at CR LF, LF and CR" do
    ws(%((string-lines "a\\r\\nb\\nc\\rd"))).should eq(%(("a" "b" "c" "d")))
    ws(%((list (string-lines "a\\n") (string-lines "a\\n\\n") (string-lines "") (string-lines "\\n")))).should eq(%((("a") ("a" "") () (""))))
    ws(%((string-lines "x\\r\\n\\r\\ny"))).should eq(%(("x" "" "y")))
  end
end

describe "(creme string) string-wrap, string-similarity, closest-matches" do
  it "fills words into lines of at most width characters" do
    ws(%((string-wrap "the quick  brown\\tfox jumps over" 10))).should eq(%(("the quick" "brown fox" "jumps over")))
    ws(%((list (string-wrap "" 5) (string-wrap "   " 5) (string-wrap "abcdefghij" 4)))).should eq(%((() () ("abcd" "efgh" "ij"))))
    expect_raises(Creme::SchemeError, /positive integer/) { ws(%((string-wrap "x" 0))) }
  end

  it "rates similarity as difflib's SequenceMatcher ratio" do
    ws(<<-SCM).should eq("(0.75 0.75 1.0 0.0 0.45454545454545453)")
      (list (string-similarity "apple" "ape") (string-similarity "abcd" "bcda") (string-similarity "" "")
            (string-similarity "" "x") (string-similarity "hello world" "world hello"))
      SCM
    ws(%((string-similarity "Quartalsbericht 2026" "Quartalbericht"))).should eq("0.8235294117647058")
  end

  it "picks the closest choices, best first, equal scores in their order" do
    ws(%((closest-matches "appel" '("ape" "apple" "peach" "puppy" "apply")))).should eq(%(("apple" "apply" "ape")))
    ws(%((closest-matches "appel" '("ape" "apple" "peach" "puppy" "apply") 1))).should eq(%(("apple")))
    ws(%((closest-matches "zzz" '("ape" "apple")))).should eq("()")
    ws(%((closest-matches "ape" '("apple" "ape") 3 0.9))).should eq(%(("ape")))
  end
end

describe "(creme string) string-normalize-spaces" do
  it "joins the words with single spaces" do
    ws(%((list (string-normalize-spaces "  a \\t b\\n\\nc  ") (string-normalize-spaces "") (string-normalize-spaces " \\n ")))).should eq(%(("a b c" "" "")))
  end

  it "splits at any whitespace, a no-break space too, and keeps other characters" do
    ws(%((string-normalize-spaces (string #\\x2003 #\\g #\\x00e4 #\\x00a0 #\\x2009 #\\x00df #\\newline)))).should eq(%("gä ß"))
  end
end

describe "(creme string) string-trim-left, string-trim-right" do
  it "trims one end" do
    ws(%((list (string-trim-left " \\t a b \\n") (string-trim-right " \\t a b \\n") (string-trim-right "") (string-trim-left "   ")))).should eq(%(("a b \\n" " \\t a b" "" "")))
  end

  it "string-blank?, presence and string-split-once" do
    w(%((list (string-blank? "") (string-blank? " \\t\\n") (string-blank? " a ")))).should eq("(#t #t #f)")
    w(%((list (presence "x") (presence "") (presence #f) (presence 5)))).should eq(%(("x" #f #f #f)))
    w(%((list (string-split-once "a=b=c" "=") (string-split-once "abc" "=") (string-split-once "=x" "=")))).should eq(%((("a" "b=c") ("abc") ("" "x"))))
  end

  it "string-or-empty gives a string back and \"\" for anything else" do
    w(%((list (string-or-empty "a") (string-or-empty #f) (string-or-empty 5) (string-or-empty '())))).should eq(%(("a" "" "" "")))
  end

  it "text-of, normalize-newlines, string-words, string-split-trim and parse-number" do
    w(%((list (text-of "a") (text-of 5) (text-of #f) (text-of '() "?") (text-of 7 "?") (text-of #f string?)))).should eq(%(("a" "5" "" "?" "7" #f)))
    w(%((normalize-newlines "a\\r\\nb\\rc\\n"))).should eq(%("a\\nb\\nc\\n"))
    w(%((list (string-words "  a  b\\tc ") (string-words "  ")))).should eq(%((("a" "b" "c") ())))
    w(%((string-split-trim " a, b ,, c," ","))).should eq(%(("a" "b" "c")))
    w(%((list (parse-number " 3 ") (parse-number "2.5") (parse-number "x") (parse-number "1/2") (parse-number "")))).should eq("(3.0 2.5 #f 0.5 #f)")
  end
end
