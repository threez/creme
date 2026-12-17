;; ===========================================================================
;; (creme macos): talk to the person at a Mac through osascript (AppleScript):
;; a dialog with buttons and a text field, a notification. creme-only (it
;; runs osascript from (creme command)); on a machine without osascript every
;; call raises.
;;
;;   (osa-dialog text ['title t] ['buttons '("Skip" "Keep" "Close")] ['default "Close"]
;;               ['input ""] ['icon 'note] ['timeout seconds])
;;       shows a dialog and waits for the answer (without 'timeout: as long as it
;;       takes). 'buttons are at most three, left to right; 'default the one
;;       Return presses (the last button without it); 'input shows a text field
;;       with that start text; 'icon is note, caution or stop.
;;       -> (button . text): the button's name and the text field's content
;;          ("" without 'input); #f when the person cancelled (Esc, or
;;          closed it). Any other failure (no osascript, a bad script)
;;          raises an error.
;;   (osa-notify text ['title t] ['subtitle s] ['sound name])
;;       shows a notification, returns when it is posted.
;;   (osa-run script ['timeout seconds])
;;       runs an AppleScript, -> what it printed (its result), without the
;;       final line break. Raises "osascript: <its error>" when it fails.
;;   (osa-quote text)   text as an AppleScript string literal ("..."), for
;;       building a script by hand.
;; ===========================================================================
(define-library (creme macos)
  (import (scheme base) (creme command) (creme data) (creme regex) (creme string) (creme extra))
  (export osa-dialog osa-notify osa-run osa-quote)
  (begin
    (define (osa-quote text)
      (string-append "\"" (string-replace (string-replace text "\\" "\\\\") "\"" "\\\"") "\""))

    (define (osa-result script timeout)
      (apply command-run "osascript" (list "-e" script) (if timeout (list 'timeout timeout) '())))

    (define (osa-failure what r)
      (error (string-append "osascript: " (let ((t (string-trim (ref r 'stderr)))) (if (string=? t "") what t)))))

    (define (osa-run script . options)
      (let* ((timeout (option-ref options 'timeout #f))
             (r (osa-result script timeout)))
        (cond ((ref r 'timed-out) (error "osascript: timed out"))
              ((eqv? (ref r 'exit) 0) (string-trim-right (ref r (quote stdout))))
              (else (osa-failure "failed" r)))))

    (define (osa-notify text . options)
      (let ((title (option-ref options 'title #f))
            (subtitle (option-ref options 'subtitle #f))
            (sound (option-ref options 'sound #f)))
        (osa-run (string-append "display notification " (osa-quote text)
                                (if title (string-append " with title " (osa-quote title)) "")
                                (if subtitle (string-append " subtitle " (osa-quote subtitle)) "")
                                (if sound (string-append " sound name " (osa-quote sound)) "")))
        #t))

    (define (join-quoted names)
      (let loop ((l names) (out ""))
        (if (null? l) out (loop (cdr l) (string-append out (if (string=? out "") "" ", ") (osa-quote (car l)))))))

    (define (osa-dialog text . options)
      (let* ((title (option-ref options 'title #f))
             (buttons (option-ref options 'buttons #f))
             (default (option-ref options 'default #f))
             (input (option-ref options 'input #f))
             (icon (option-ref options 'icon #f))
             (timeout (option-ref options 'timeout #f))
             (script (string-append
                       "display dialog " (osa-quote text)
                       (if title (string-append " with title " (osa-quote title)) "")
                       (if input (string-append " default answer " (osa-quote input)) "")
                       (if buttons (string-append " buttons {" (join-quoted buttons) "}") "")
                       (if default (string-append " default button " (osa-quote default)) "")
                       (if icon (string-append " with icon " (symbol->string icon)) "")))
             (r (osa-result script timeout)))
        (cond ((ref r 'timed-out) (error "osascript: timed out"))
              ((eqv? (ref r 'exit) 0)
               ;; "button returned:Close, text returned:the text" (no text part without 'input)
               (let* ((out (string-trim (ref r 'stdout)))
                      (button (regexp-search (regexp "button returned:([^,]*)") out))
                      (note (regexp-search (regexp "(?s)text returned:(.*)$") out)))
                 (cons (if button (string-trim (cadr button)) "")
                       (if note (string-trim (cadr note)) ""))))
              ;; Esc or closing the dialog: error -128
              ((string-contains? (ref r 'stderr) "(-128)") #f)
              (else (osa-failure "failed" r)))))))
