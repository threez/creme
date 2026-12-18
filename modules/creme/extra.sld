;; ===========================================================================
;; (creme extra): this project's own non-R7RS conveniences
;;
;; File-based library (resolved via library_search_path, same mechanism
;; (creme sxql) uses) rather than compiled into the interpreter binary,
;; since every export here is expressible in plain R7RS with no opaque
;; foreign object, stateful handle, or third-party Crystal library
;; involved — see modules/creme/sxql.sld's own header comment for the same
;; rationale.
;;
;; Not auto-imported anywhere (unlike (scheme base)/(scheme write), which
;; the REPL still auto-imports at construction — see
;; src/creme/interpreter/base_library.cr's AUTO_IMPORTED_LIBRARIES).
;; Auto-importing a file-based library would mean reading it off
;; library_search_path before any script runs, which an embedder who
;; never sets library_search_path shouldn't be forced into. Every script
;; that wants filter/reduce/println/etc. must (import (creme extra))
;; explicitly, same as any other file-based library.
;;
;; SRFI-1-style list procedures (filter/reduce/fold*/any/every/count/
;; iota/partition/cons*/append-map/filter-map/last-pair/last/delete/
;; delete!/take/drop/take-right/delete-duplicates), the option lookup every
;; creme library with trailing 'key value options shares (option-ref),
;; interpreter-agnostic printing helpers (print/println), and legacy
;; R5RS numeric-tower aliases (exact->inexact/inexact->exact, both exact
;; synonyms for R7RS's own inexact/exact) plus float?.
;;
;; Does NOT include caddr/cdddr/cadddr/first/second/third/rest/add1/
;; sub1/1+/identity/range — those are PRELUDE conveniences defined
;; directly in @base_env (see interpreter/prelude.cr) rather than
;; exported through any library; caddr/cdddr/cadddr are also real
;; (scheme cxr) exports for scripts that want them portably. The prelude's
;; `last` is exported here too (SRFI-1), because a program that has an
;; (import ...) does not see the prelude.
;;
;; Deliberately excludes macro?/gensym: both are genuine interpreter-level
;; operations with no R7RS equivalent (macro? needs Crystal-side
;; is_a?(Macro) introspection; a real R7RS syntax-rules transformer isn't
;; a first-class runtime value at all, so there's no way to even ask the
;; question portably — and gensym has no R7RS analog since hygienic
;; syntax-rules expansion generates fresh identifiers automatically,
;; without a runtime call). Both moved to (creme introspection) instead —
;; see src/creme/interpreter/creme_libraries.cr.
;; ===========================================================================

(define-library (creme extra)
  (export
    any append-map cons* count delete delete!
    every exact->inexact filter filter-map float? foldl foldr
    inexact->exact iota last-pair map-indexed partition print println
    reduce take drop take-right last delete-duplicates option-ref times write-to-string
    error-text error-tagged? reraise)
  (import (scheme base) (scheme write))
  (begin
    ;; (error-text e [otherwise]) -> what went wrong as text: an error's message,
    ;; a raised string as it is, else otherwise (default "error").
    (define (error-text e . otherwise)
      (cond ((error-object? e) (error-object-message e))
            ((string? e) e)
            ((pair? otherwise) (car otherwise))
            (else "error")))

    ;; (error-tagged? e tag) -> whether e is an error raised as
    ;; (error "message" 'tag ...): its first irritant is the symbol tag. A
    ;; program tells its own errors from others this way.
    (define (error-tagged? e tag)
      (and (error-object? e)
           (let ((irritants (error-object-irritants e)))
             (and (pair? irritants) (eq? (car irritants) tag)))))

    ;; (reraise e) -> raises e again: an error object with its message and
    ;; irritants (so it can be caught as an error again), anything else as it is.
    (define (reraise e)
      (if (error-object? e)
          (apply error (error-object-message e) (error-object-irritants e))
          (raise e)))

    ;; (times n body ...) — run body n times, purely for its side effects
    ;; (a fresh loop variable isn't bound the way `do` normally provides
    ;; one, since callers using this just want repetition, not an index).
    (define-syntax times
      (syntax-rules ()
        ((_ n body ...)
         (do ((%times-i 0 (+ %times-i 1))) ((= %times-i n))
           body ...))))

    ;; filter, foldr, take, any and every loop rather than recurse, so a long
    ;; list (more than the VM's call depth, about 5000) works.
    (define (filter pred lst)
      (let loop ((lst lst) (acc '()))
        (cond ((null? lst) (reverse acc))
              ((pred (car lst)) (loop (cdr lst) (cons (car lst) acc)))
              (else (loop (cdr lst) acc)))))

    (define (reduce f init lst)
      (if (null? lst)
          init
          (reduce f (f init (car lst)) (cdr lst))))

    (define foldl reduce)

    (define (foldr f init lst)
      (let loop ((lst (reverse lst)) (acc init))
        (if (null? lst)
            acc
            (loop (cdr lst) (f (car lst) acc)))))

    ;; (take lst n) / (drop lst n) — SRFI-1: the first n elements, and the
    ;; suffix after them. Clamp at the list end (never error on a short list)
    ;; and treat n<=0 as "none"/"all" respectively.
    (define (take lst n)
      (let loop ((lst lst) (n n) (acc '()))
        (if (or (<= n 0) (null? lst)) (reverse acc) (loop (cdr lst) (- n 1) (cons (car lst) acc)))))

    (define (drop lst n)
      (if (or (<= n 0) (null? lst)) lst (drop (cdr lst) (- n 1))))

    ;; (take-right lst n) — SRFI-1: the last n elements (a shared tail of
    ;; lst). Clamps like take: all of a shorter list, () for n<=0.
    (define (take-right lst n)
      (let loop ((lead (drop lst n)) (lag lst))
        (if (pair? lead) (loop (cdr lead) (cdr lag)) (if (<= n 0) '() lag))))

    ;; (delete-duplicates lst [=]) — SRFI-1: lst without its later
    ;; duplicates (by =, default equal?); the first of each stays, in order.
    (define (delete-duplicates lst . eq)
      (let ((same? (if (pair? eq) (car eq) equal?)))
        (let loop ((lst lst) (seen '()))
          (cond ((null? lst) (reverse seen))
                ((let in? ((s seen)) (and (pair? s) (or (same? (car s) (car lst)) (in? (cdr s)))))
                 (loop (cdr lst) seen))
                (else (loop (cdr lst) (cons (car lst) seen)))))))

    ;; (option-ref opts key [default]) — the value after key in an options
    ;; list of 'key value pairs, as creme's procedures take them last:
    ;; (command-run "ls" '() 'timeout 5) looks up 'timeout in ('timeout 5).
    ;; The first occurrence wins; default (#f when not given) otherwise.
    (define (option-ref opts key . default)
      (let loop ((opts opts))
        (cond ((or (null? opts) (null? (cdr opts))) (if (pair? default) (car default) #f))
              ((eq? (car opts) key) (cadr opts))
              (else (loop (cddr opts))))))

    ;; (write-to-string v) — v's `write` (machine-readable) external
    ;; representation as a string, via an output-string port.
    (define (write-to-string v)
      (let ((p (open-output-string)))
        (write v p)
        (get-output-string p)))

    ;; (iota count [start [step]]) — SRFI-1: a list of count numbers
    ;; starting at start (default 0), stepping by step (default 1).
    (define (iota count . opt)
      (if (< count 0) (error "iota: count must be non-negative"))
      (let ((start (if (pair? opt) (car opt) 0))
            (step (if (and (pair? opt) (pair? (cdr opt))) (cadr opt) 1)))
        (let loop ((i 0) (cur start) (acc '()))
          (if (= i count)
              (reverse acc)
              (loop (+ i 1) (+ cur step) (cons cur acc))))))

    ;; (any pred list...) / (every pred list...) — SRFI-1: short-circuit
    ;; on the first success/failure, stopping at the shortest list.
    (define (any pred . lists)
      (let loop ((lists lists))
        (if (memq '() lists)
            #f
            (or (apply pred (map car lists))
                (loop (map cdr lists))))))

    (define (every pred . lists)
      (let loop ((lists lists))
        (if (memq '() lists)
            #t
            (let ((result (apply pred (map car lists))))
              (cond ((not result) #f)
                    ((memq '() (map cdr lists)) result)
                    (else (loop (map cdr lists))))))))

    (define (count pred . lists)
      (let loop ((lists lists) (total 0))
        (if (or (null? lists) (null? (car lists)))
            total
            (loop (map cdr lists) (if (apply pred (map car lists)) (+ total 1) total)))))

    ;; (partition pred list) — two values, matching then non-matching.
    (define (partition pred lst)
      (let loop ((lst lst) (yes '()) (no '()))
        (cond ((null? lst) (values (reverse yes) (reverse no)))
              ((pred (car lst)) (loop (cdr lst) (cons (car lst) yes) no))
              (else (loop (cdr lst) yes (cons (car lst) no))))))

    ;; (filter-map f list...) — maps then drops falsy results.
    (define (filter-map f . lists)
      (let loop ((lists lists) (acc '()))
        (if (or (null? lists) (null? (car lists)))
            (reverse acc)
            (let ((result (apply f (map car lists))))
              (loop (map cdr lists) (if result (cons result acc) acc))))))

    ;; (append-map f list...) — maps then appends (flattens) the results.
    (define (append-map f . lists)
      (apply append (apply map f lists)))

    ;; (delete x list [=]) — removes every element equal? (or =-per the
    ;; optional comparator) to x.
    (define (delete x lst . opt)
      (define same? (if (pair? opt) (car opt) equal?))
      (filter (lambda (candidate) (not (same? x candidate))) lst))
    (define delete! delete)

    (define (cons* . args)
      (let loop ((args args))
        (if (null? (cdr args))
            (car args)
            (cons (car args) (loop (cdr args))))))

    (define (last-pair lst)
      (if (pair? (cdr lst)) (last-pair (cdr lst)) lst))

    ;; (last lst) — SRFI-1: the last element of a non-empty list.
    (define (last lst) (car (last-pair lst)))

    ;; (map-indexed f list) — f applied to each element AND its 0-based
    ;; index; e.g. used to unroll a fixed-size, compile-time-known-length
    ;; structure (one vector-ref/vector-set! pair per element, literal
    ;; index baked in) instead of needing a run-time loop.
    (define (map-indexed f lst)
      (let loop ((lst lst) (i 0) (acc '()))
        (if (null? lst)
            (reverse acc)
            (loop (cdr lst) (+ i 1) (cons (f (car lst) i) acc)))))

    (define exact->inexact inexact)
    (define inexact->exact exact)
    (define (float? x) (inexact? x))

    (define (print . args)
      (for-each display args))

    (define (println . args)
      (for-each display args)
      (newline))))
