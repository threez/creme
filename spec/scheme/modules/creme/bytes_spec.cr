require "../../../spec_helper"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme bytes)) #{src}").write_string
end

describe "(creme bytes)" do
  it "turns bytes into one character each and back" do
    w(%((let ((s (bytes->string (bytevector 104 228 255 0)))) (list (map char->integer (string->list s)) (string->bytes s)))))
      .should eq("((104 228 255 0) #u8(104 228 255 0))")
    w(%((list (bytes->string (bytevector)) (string->bytes "") (list->bytevector '(1 2)))))
      .should eq(%(("" #u8() #u8(1 2))))
  end

  it "converts megabytes with bytes above 127 in one pass" do
    w(%((string-length (bytes->string (make-bytevector 4000000 200))))).should eq("4000000")
    w(%((bytevector-length (string->bytes (make-string 4000000 (integer->char 200)))))).should eq("4000000")
  end

  it "refuses a character that is not a byte" do
    expect_raises(Creme::SchemeRuntimeError, /not a byte/) { w(%((string->bytes (string #\\a (integer->char 256))))) }
  end
end
