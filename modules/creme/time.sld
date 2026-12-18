;; (creme time): thin re-export frontend over (creme builtin time)
;; (the richer, creme-only family — see modules/scheme/time.sld for the
;; small R7RS (scheme time) SRFI-170-ish subset, which is actually a
;; DIFFERENT native family, "scheme-time", not this one).
;;
;; Two representations of an instant:
;;   - epoch seconds, a float (current-time, string->time, time->string, time-add ...);
;;   - exact microseconds since the epoch, an integer ("us": current-us, iso->us, us->iso, us->string, local->us),
;;     for timestamps that must order, compare and round-trip exactly.
;; time->us and us->time convert. Calendar dates are days since 1970-01-01: date->days, days->date, weekday,
;; leap-year?, days-in-month, date-valid?, iso-date->days, days->iso-date. Zones are IANA names
;; ("Europe/Berlin"), "UTC" or "local"; a wall time that a zone skips or repeats resolves as Python's zoneinfo does
;; with fold=0.
;;
;;   (now-iso [options])  now, as time->iso; (today ['zone name]) and (date-string t ['zone name])
;;   the date as "2026-12-18" (zone default UTC); (seconds-since t); seconds-per-minute, -hour, -day
;;   (time->iso t ['zone name] ['digits 0|3|6] ['minutes #t])   epoch seconds -> ISO 8601, as us->iso
(define-library (creme time)
  (import (scheme base) (creme builtin time))
  (export current-time string->time time->string time-add time-day
          time-difference time-hour time-minute time-month time-second
          time-year
          current-us time->us us->time iso->us us->iso us->string local->us zone-valid?
          date->days days->date leap-year? days-in-month date-valid? weekday iso-date->days days->iso-date
          time->iso now-iso date-string today seconds-since
          seconds-per-minute seconds-per-hour seconds-per-day)
  (begin
    (define (time->iso t . opts) (apply us->iso (time->us t) opts))

    (define seconds-per-minute 60)
    (define seconds-per-hour 3600)
    (define seconds-per-day 86400)

    ;; (now-iso ['zone name] ['digits 0|3|6] ['minutes #t]) -> now, as time->iso
    (define (now-iso . opts) (apply time->iso (current-time) opts))

    ;; (date-string t ['zone name]) -> "2026-12-18", the date of t in that zone (default UTC)
    (define (date-string t . opts)
      (time->string t "%Y-%m-%d" (let loop ((o opts)) (cond ((or (null? o) (null? (cdr o))) "UTC") ((eq? (car o) 'zone) (cadr o)) (else (loop (cddr o)))))))

    ;; (today ['zone name]) -> today's date, as date-string
    (define (today . opts) (apply date-string (current-time) opts))

    ;; (seconds-since t) -> whole seconds from t (epoch seconds) to now, rounded
    (define (seconds-since t) (exact (round (- (current-time) t))))))
