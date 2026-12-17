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
;;   (time->iso t ['zone name] ['digits 0|3|6] ['minutes #t])   epoch seconds -> ISO 8601, as us->iso
(define-library (creme time)
  (import (scheme base) (creme builtin time))
  (export current-time string->time time->string time-add time-day
          time-difference time-hour time-minute time-month time-second
          time-year
          current-us time->us us->time iso->us us->iso us->string local->us zone-valid?
          date->days days->date leap-year? days-in-month date-valid? weekday iso-date->days days->iso-date
          time->iso)
  (begin
    (define (time->iso t . opts) (apply us->iso (time->us t) opts))))
