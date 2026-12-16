;; ===========================================================================
;; (creme streak): report what keeps failing, not every hiccup.
;;
;; A program that polls several sources (an inbox, an API) wants to hear
;; about one only when it has failed several runs in a row, and then not on
;; every run. The state is plain data (see (creme data)), so it can live in
;; a JSON file ((creme json-file)) between runs:
;;
;;   ((source ((fails . 2) (reported_at . "2026-12-16T09:15+00:00"))) ...)
;;
;;   (streak-update state results 'option value ...)
;;       -> (values new-state reports)
;;       results: ((source . errors) ...), errors a list, '() for a run
;;       that went well (which resets that source).
;;       reports: one per source to report now,
;;         ((source . "name") (failed_runs_in_a_row . N) (errors . FIRST-3))
;;       Options:
;;         'after N        report from the Nth failure in a row (default 3)
;;         'every SECONDS  then at most this often (default 10800, 3 hours)
;;         'urgent? PRED   (PRED errors) true reports at once, whatever the
;;                         count (a login that expired will not heal)
;;         'now SECONDS    the time to use (default: the current time)
;; ===========================================================================

(define-library (creme streak)
  (import (scheme base) (scheme cxr) (creme time) (creme data))
  (export streak-update)
  (begin
    (define (option opts key default)
      (cond ((or (null? opts) (null? (cdr opts))) default)
            ((eq? (car opts) key) (cadr opts))
            (else (option (cddr opts) key default))))

    (define (timestamp t)
      (time->string t "%Y-%m-%dT%H:%M+00:00"))

    (define (time-of text)
      (and (string? text)
           (guard (e (#t #f))
             (string->time text))))

    (define (first-n xs n)
      (if (or (null? xs) (= n 0)) '() (cons (car xs) (first-n (cdr xs) (- n 1)))))

    (define (streak-update state results . opts)
      (let ((after (option opts 'after 3))
            (every (option opts 'every 10800))
            (urgent? (option opts 'urgent? (lambda (errors) #f)))
            (now (option opts 'now (current-time))))
        (let loop ((rs results) (state (or state '())) (reports '()))
          (if (null? rs)
              (values state (reverse reports))
              (let* ((source (caar rs))
                     (errors (or (cdar rs) '()))
                     (fails (or (ref state source 'fails) 0))
                     (last (time-of (ref state source 'reported_at))))
                (if (null? errors)
                    (loop (cdr rs) (put state source '((fails . 0) (reported_at . #f))) reports)
                    (let* ((n (+ fails 1))
                           (due (and (or (>= n after) (urgent? errors))
                                     (or (not last) (>= (- now last) every))))
                           (entry (list (cons 'fails n)
                                        (cons 'reported_at (if due (timestamp now) (ref state source 'reported_at))))))
                      (loop (cdr rs)
                            (put state source entry)
                            (if due
                                (cons (list (cons 'source (if (symbol? source) (symbol->string source) source))
                                            (cons 'failed_runs_in_a_row n)
                                            (cons 'errors (first-n errors 3)))
                                      reports)
                                reports)))))))))))
