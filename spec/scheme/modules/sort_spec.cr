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

  it "keeps equal elements in order inside descending runs" do
    w("(list-sort (lambda (a b) (< (car a) (car b))) '((3 . a) (2 . b) (2 . c) (1 . d) (1 . e) (0 . f) (5 . g) (5 . h)))")
      .should eq("((0 . f) (1 . d) (1 . e) (2 . b) (2 . c) (3 . a) (5 . g) (5 . h))")
  end

  it "computes each key once" do
    w("(let ((calls 0)) (let ((s (sort-by (lambda (x) (set! calls (+ calls 1)) (- x)) < '(4 1 3 5 2 9 0)))) (list s calls)))")
      .should eq("((9 5 4 3 2 1 0) 7)")
  end

  it "agrees with a plain stable sort on mixed input" do
    w(<<-SCM).should eq("#t")
      (define (insertion less? xs)
        (let loop ((xs xs) (out '()))
          (if (null? xs) out
              (loop (cdr xs) (let ins ((ys out))
                               (cond ((null? ys) (list (car xs)))
                                     ((less? (car xs) (car ys)) (cons (car xs) ys))
                                     (else (cons (car ys) (ins (cdr ys))))))))))
      (define seed 7)
      (define (next!) (set! seed (modulo (+ (* seed 1103515245) 12345) 2147483648)) (quotient seed 65536))
      (define less? (lambda (a b) (< (car a) (car b))))
      (let loop ((n 0) (ok #t))
        (if (= n 60) ok
            (let ((xs (let fill ((i 0) (out '()))
                        (if (= i n) out
                            (fill (+ i 1) (cons (cons (modulo (next!) (+ 1 (quotient n 3))) i) out))))))
              (loop (+ n 1) (and ok (equal? (list-sort less? xs) (insertion less? xs)))))))
      SCM
  end

  it "sorts a list longer than the call depth" do
    w("(let ((s (list-sort < (reverse (iota 30000))))) (list (length s) (car s) (list-ref s 29999)))")
      .should eq("(30000 0 29999)")
  end
end
