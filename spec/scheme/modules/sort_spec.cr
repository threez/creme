require "../../spec_helper"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme sort) (creme extra)) #{src}").write_string
end

describe "(creme sort)" do
  it "sorts stably: elements neither less than the other keep their order" do
    w("(list-sort (lambda (a b) (< (car a) (car b))) '((2 . a) (1 . b) (2 . c) (1 . d) (0 . e)))")
      .should eq("((0 . e) (1 . b) (1 . d) (2 . a) (2 . c))")
  end

  it "sorts by a key, and the empty and one-element lists" do
    w("(list (sort-by car > '((1 x) (3 y) (2 z))) (list-sort < '()) (list-sort < '(3)))")
      .should eq("(((3 y) (2 z) (1 x)) () (3))")
  end

  it "sorts a list longer than the call depth" do
    w("(let ((s (list-sort < (reverse (iota 30000))))) (list (length s) (car s) (list-ref s 29999)))")
      .should eq("(30000 0 29999)")
  end
end
