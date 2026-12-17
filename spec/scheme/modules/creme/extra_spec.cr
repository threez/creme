require "../../../spec_helper"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme extra)) #{src}").write_string
end

describe "(creme extra) take-right, last, delete-duplicates, option-ref" do
  it "takes the last n elements, clamped" do
    w(%((list (take-right '(1 2 3 4) 2) (take-right '(1 2) 5) (take-right '(1 2) 0) (take-right '() 3)))).should eq("((3 4) (1 2) () ())")
  end

  it "exports last, which a program with an import does not get from the prelude" do
    w(%((list (last '(1 2 3)) (last '(x))))).should eq("(3 x)")
  end

  it "deletes later duplicates, keeping the first of each in order" do
    w(%((delete-duplicates '(a b a c b "x" "x")))).should eq(%((a b c "x")))
    w(%((delete-duplicates '(1 2 3 4 5) (lambda (a b) (= (modulo a 2) (modulo b 2)))))).should eq("(1 2)")
  end

  it "looks an option up in a 'key value list" do
    w(<<-SCM).should eq("(5 #f none 1 odd)")
      (list (option-ref '(timeout 5 env ()) 'timeout) (option-ref '(timeout 5) 'env) (option-ref '(timeout 5) 'env 'none)
            (option-ref '(a 1 a 2) 'a) (option-ref '(a) 'a 'odd))
      SCM
  end
end
