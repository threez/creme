;; ===========================================================================
;; (creme sort): a generic list sort, plus a key-extracting convenience
;;
;; File-based library (resolved via library_search_path, same mechanism
;; (creme table)/(creme numfmt)/(creme extra) use) rather than compiled into
;; the interpreter binary, since every export here is expressible in plain
;; R7RS with no opaque foreign object, stateful handle, or third-party
;; Crystal library involved — see modules/creme/extra.sld's own header
;; comment for the same rationale. `(creme treelist)`'s treelist-sort/
;; mutable-treelist-sort! are a different, unrelated thing: those sort
;; treelist values (this project's own persistent-vector-like data
;; structure), not plain lists.
;;
;;   (list-sort less? lst)          -> lst, stably sorted ascending by
;;                                      less? (a proper "a should come
;;                                      before b" predicate, e.g. < for
;;                                      ascending numbers, string<? for
;;                                      ascending strings). A plain
;;                                      top-down merge sort --
;;                                      O(n log n), and stable (two
;;                                      elements neither less? than the
;;                                      other keep their original relative
;;                                      order), same guarantee SRFI 132's
;;                                      list-sort (the same name/contract
;;                                      this mirrors) makes.
;;   (sort-by key-fn less? lst)     -> lst, stably sorted by comparing
;;                                      (key-fn elem) across elements with
;;                                      less?, instead of comparing whole
;;                                      elements directly -- e.g. (sort-by
;;                                      cadr > rows) sorts a list of rows
;;                                      by their own second element,
;;                                      descending, without writing out
;;                                      (lambda (a b) (> (cadr a) (cadr b)))
;;                                      at the call site.
;;
;; Not auto-imported anywhere — every script that wants list-sort/sort-by
;; must (import (creme sort)) explicitly, same as any other file-based
;; library.
;; ===========================================================================

(define-library (creme sort)
  (export list-sort sort-by)
  (import (scheme base))
  (begin
    ;; Merges two already-sorted (by less?) lists into one sorted list.
    ;; Picks from `a` on a tie (not less? in either direction) so an
    ;; earlier-in-the-original-list element stays earlier -- this is what
    ;; makes the whole sort stable.
    ;; A loop, not a recursion per element: a list longer than the VM's call
    ;; depth (about 5000) must sort too.
    (define (merge-sorted less? a b)
      (let loop ((a a) (b b) (acc '()))
        (cond
         ((null? a) (append-reverse acc b))
         ((null? b) (append-reverse acc a))
         ((less? (car b) (car a)) (loop a (cdr b) (cons (car b) acc)))
         (else (loop (cdr a) b (cons (car a) acc))))))

    ;; (reverse acc) followed by tail, without building the reversed list twice.
    (define (append-reverse acc tail)
      (if (null? acc) tail (append-reverse (cdr acc) (cons (car acc) tail))))

    ;; The list cut into its runs, each in order: an ascending one (no element less than the one before it) as it
    ;; is, a strictly descending one reversed (it holds no equal elements, so this keeps the sort stable).
    (define (runs less? lst)
      (let loop ((xs lst) (out '()))
        (if (null? xs)
            (reverse out)
            (let ((first (car xs)))
              (if (or (null? (cdr xs)) (not (less? (cadr xs) first)))
                  (let up ((prev first) (rest (cdr xs)) (run (list first)))
                    (if (and (pair? rest) (not (less? (car rest) prev)))
                        (up (car rest) (cdr rest) (cons (car rest) run))
                        (loop rest (cons (reverse run) out))))
                  (let down ((prev first) (rest (cdr xs)) (run (list first)))
                    (if (and (pair? rest) (less? (car rest) prev))
                        (down (car rest) (cdr rest) (cons (car rest) run))
                        (loop rest (cons run out)))))))))

    ;; neighbouring runs merged two by two, in order, until one is left
    (define (merge-runs less? rs)
      (if (null? (cdr rs))
          (car rs)
          (merge-runs less?
                      (let pairs ((rs rs) (out '()))
                        (cond ((null? rs) (reverse out))
                              ((null? (cdr rs)) (reverse (cons (car rs) out)))
                              (else (pairs (cddr rs) (cons (merge-sorted less? (car rs) (cadr rs)) out))))))))

    ;; (list-sort less? lst) -> see this file's own header comment. A natural merge sort: input already in order
    ;; (or in reverse) costs one pass.
    (define (list-sort less? lst)
      (if (or (null? lst) (null? (cdr lst)))
          lst
          (merge-runs less? (runs less? lst))))

    ;; (sort-by key-fn less? lst) -> see this file's own header comment. Each key is computed once.
    (define (sort-by key-fn less? lst)
      (map cdr (list-sort (lambda (a b) (less? (car a) (car b))) (map (lambda (x) (cons (key-fn x) x)) lst))))))
