require "../../spec_helper"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme extra)) #{src}").write_string
end

describe "extra module" do
  it "times runs its body n times purely for side effects" do
    w(<<-SCHEME).should eq("3")
      (define count 0)
      (times 3 (set! count (+ count 1)))
      count
      SCHEME
  end

  it "filters, folds, takes and tests lists longer than the call depth" do
    w(<<-SCHEME).should eq("(10000 199990000 15000 19999 #t)")
      (define big (iota 20000))
      (list (length (filter even? big)) (foldr + 0 big) (length (take big 15000))
            (any (lambda (x) (and (> x 19998) x)) big) (every (lambda (x) (< x 20000)) big))
      SCHEME
  end

  it "keeps the list procedures' results and order" do
    w(<<-SCHEME).should eq("((1 3 5) (1 (2 (3 0))) (1 2 3) () #t #t #f #t 7)")
      (list (filter odd? '(1 2 3 4 5)) (foldr list 0 '(1 2 3)) (take '(1 2 3) 5) (take '(1 2 3) 0)
            (any = '(1 2 3) '(3 2 1)) (every < '(1 2) '(2 3 0)) (any odd? '()) (every odd? '())
            (every (lambda (x) x) '(1 2 7)))
      SCHEME
  end

  it "times with n = 0 runs the body zero times" do
    w(<<-SCHEME).should eq("0")
      (define count 0)
      (times 0 (set! count (+ count 1)))
      count
      SCHEME
  end
end
