;; ===========================================================================
;; (creme data): plain data -- JSON the way most programs want to read it.
;;
;; An object is an alist with symbol keys, an array a list, null #f, so
;; map/filter/length and assq work on what a JSON API or a command gives
;; (see Creme::JsonData in src/creme/modules/creme/json.cr for the exact
;; rules, both ways):
;;
;;   (json->data "{\"id\":7,\"tags\":[\"a\"]}")   -> ((id . 7) (tags "a"))
;;   (data->json '((id . 7) (tags "a")))         -> "{\"id\":7,\"tags\":[\"a\"]}"
;;   (data->json x 'pretty)                      -> the same, indented
;;   (json->data text 'exact)   null as json-null and {} as json-empty-object
;;                              (not #f and '()), so data->json writes back
;;                              the same JSON; json-null is true to `if`, so
;;                              test it with eq?
;;
;; Reading and building such data:
;;
;;   (ref x 'key ...)      nested lookup by key (a symbol or a string) or by
;;                         list index; #f when anything on the way is
;;                         missing. A key written with - also finds the key
;;                         written with _ (JSON's snake_case):
;;                         (ref t 'last-activity-at), (ref xs 0 'id)
;;   (pick x 'key ...)     an alist of just these keys, #f for a missing one
;;   (where key value xs)  the objects in xs whose key is (equal?) value
;;   (put x 'key value)    x with key set to value: replaced in place, or
;;                         added at the end
;;   (omit x 'key ...)     x without these keys
;;
;;   (object? x)           whether x is an object: a non-empty list of
;;                         (symbol . value) pairs ('() and json-empty-object
;;                         are not: test them yourself)
;;   (json-object? x)      an object as (json->data text 'exact) reads it:
;;                         (object? x) or json-empty-object
;;   (object-or-empty? x)  (json-object? x) or '()
;;   (nullable x)          x, or json-null when x is #f, to write a missing
;;                         value as null
;;   (nullify x)           x with every #f (in lists and pairs, not in the
;;                         key of a pair) replaced by json-null
;;   (truthy x)            x when it holds something: not #f, json-null,
;;                         json-empty-object, '(), 0 or ""; else #f
;;
;;   json-null             written as null, where #f would be written as false
;;   json-empty-object     written as {}, where '() would be written as []
;;
;; (creme json) keeps creme's own mapping (vectors, string keys, null as
;; '()); this library is for programs that pass JSON around.
;; ===========================================================================

(define-library (creme data)
  (import (scheme base) (scheme char) (except (creme builtin json) json-empty-object)
          (rename (only (creme builtin json) json-empty-object) (json-empty-object empty-object)))
  (export json->data data->json ref pick where put omit object? json-object? object-or-empty? nullable nullify truthy json-null json-empty-object)
  (begin
    ;; What data->json writes as null (reading gives #f for null): for output
    ;; that must say null, not false. It is the eof object, which is not data.
    (define json-null (eof-object))
    ;; What data->json writes as {}, where '() would be written as [].
    (define json-empty-object (empty-object))
    (define (object? x)
      (and (pair? x)
           (let loop ((x x))
             (cond ((null? x) #t)
                   ((and (pair? x) (pair? (car x)) (symbol? (caar x))) (loop (cdr x)))
                   (else #f)))))
    (define (json-object? x) (or (eq? x json-empty-object) (object? x)))
    (define (object-or-empty? x) (or (null? x) (json-object? x)))
    (define (nullable x) (if x x json-null))
    (define (nullify x)
      (cond ((not x) json-null)
            ((list? x) (map nullify x))
            ((pair? x) (cons (nullify (car x)) (nullify (cdr x))))
            (else x)))
    (define (truthy x)
      (and x
           (not (eq? x json-null))
           (not (eq? x json-empty-object))
           (not (null? x))
           (not (and (number? x) (zero? x)))
           (not (equal? x ""))
           x))
    (define (key-of k)
      (cond ((symbol? k) k)
            ((string? k) (string->symbol k))
            (else k)))

    (define (lookup key alist)
      (cond ((not (pair? alist)) #f)
            ((and (pair? (car alist)) (eq? (caar alist) key)) (car alist))
            (else (lookup key (cdr alist)))))

    (define (underscored key)
      (string->symbol
        (list->string (map (lambda (c) (if (char=? c #\-) #\_ c))
                           (string->list (symbol->string key))))))

    (define (entry x key)
      (or (lookup key x)
          (and (symbol? key) (lookup (underscored key) x))))

    (define (step x k)
      (cond ((not x) #f)
            ((and (integer? k) (list? x))
             (if (and (>= k 0) (< k (length x))) (list-ref x k) #f))
            ((pair? x)
             (let ((hit (entry x (key-of k))))
               (and hit (cdr hit))))
            (else #f)))

    (define (ref x . keys)
      (if (null? keys)
          x
          (apply ref (step x (car keys)) (cdr keys))))

    (define (pick x . keys)
      (map (lambda (k) (cons (key-of k) (ref x k))) keys))

    (define (where key value xs)
      (let loop ((xs xs) (out '()))
        (cond ((null? xs) (reverse out))
              ((equal? (ref (car xs) key) value) (loop (cdr xs) (cons (car xs) out)))
              (else (loop (cdr xs) out)))))

    ;; The key x has for k: itself, or its _ spelling when only that is there.
    (define (stored-key x k)
      (let* ((key (key-of k))
             (hit (and (list? x) (entry x key))))
        (if hit (car hit) key)))

    (define (put x k value)
      (let ((key (stored-key x k)))
        (let loop ((xs (if (list? x) x '())) (out '()) (found #f))
          (cond ((null? xs)
                 (reverse (if found out (cons (cons key value) out))))
                ((and (pair? (car xs)) (eq? (caar xs) key))
                 (loop (cdr xs) (if found out (cons (cons key value) out)) #t))
                (else (loop (cdr xs) (cons (car xs) out) found))))))

    (define (omit x . keys)
      (let ((gone (map (lambda (k) (stored-key x k)) keys)))
        (let loop ((xs (if (list? x) x '())) (out '()))
          (cond ((null? xs) (reverse out))
                ((and (pair? (car xs)) (memq (caar xs) gone)) (loop (cdr xs) out))
                (else (loop (cdr xs) (cons (car xs) out)))))))))
