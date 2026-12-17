;; ===========================================================================
;; (creme google gog): gog, the command line for Google Workspace (Gmail,
;; Chat, Drive, Calendar, ...), from a creme program: reads that cannot
;; write, writes that enable exactly the commands they need, downloads with
;; a size cap, and one table of what a failure means.
;;
;;   (make-gog ['path p] ['account email] ['timeout seconds])
;;       a handle: the gog program ($GOG_PATH, else /opt/homebrew/bin/gog
;;       when it is there, else gog on PATH), the account passed as
;;       --account (default: gog's own), the default timeout (120 s).
;;   (gog-read gog args ['timeout s] ['exact #t] ['json #f] ['empty-ok #f])
;;       runs gog with --json --readonly --gmail-no-send --no-input
;;       --color=never and gives its JSON as data, #f when it printed
;;       nothing ('empty-ok #f: a parse error). A JSON object with an
;;       "error" member that is not null is a failure too.
;;       'exact reads null as json-null and {} as json-empty-object
;;       (json->data's 'exact); 'json #f leaves out --json, for commands
;;       that print JSON of their own (gmail raw).
;;   (gog-read-all gog list-of-args ['workers n] ['timeout s] ['exact #t] ['empty-ok #f])
;;       several reads at once, at most n (6) at a time: a list in the same
;;       order of each one's data or its gog error object.
;;   (gog-write gog args 'allow "chat.messages.create,..." ['gmail-send #t]
;;              ['timeout s] ['exact #t])
;;       runs gog with only the commands in 'allow enabled
;;       (--enable-commands-exact; GOG_READONLY and GOG_ENABLE_COMMANDS
;;       cleared) and Gmail sending off unless 'gmail-send #t; its JSON as
;;       data, the text (trimmed, lines ending in \n) when it printed no
;;       JSON, #f when it printed nothing.
;;   (gog-download gog args path ['stdout #t] ['json #t] ['max-bytes n] ['timeout s])
;;       a read (gog-read's flags but --json) that leaves a file at path:
;;       gog's stdout written there ('stdout #t), or a file gog writes
;;       itself (its --out in args). #t, or with 'json #t (not with
;;       'stdout) gog runs with --json and its answer is returned as data.
;;       A file past max-bytes is a too-large error (and with 'stdout, gog
;;       is stopped as soon as it passes).
;;   (gog-write-all gog list-of-args 'allow "..." ['workers 6] [...])
;;       several gog-write at once, at most workers at a time, with the same
;;       options: a list in the same order of each one's output or its gog
;;       error object.
;;   (gog-retry thunk ['tries 3] ['wait 25] ['when pred])
;;       calls thunk again, after wait seconds, while it fails with an error
;;       pred accepts (default: a gog error of kind rate-limited). wait may
;;       be a procedure of the try that failed (1, 2, ...): its seconds.
;;   (gog-accounts gog)              gog's logins: `gog auth list`'s accounts
;;   (gog-account-with gog scope [email])
;;       (values email found?): the login whose scopes contain scope (e.g.
;;       "/auth/gmail."), only email when given; else (values email-or-first
;;       #f).
;;   (gog-error? e) (gog-error-kind e) (gog-error-exit e) (gog-error-code e)
;;   (gog-error-output e)
;;       a gog failure (an error object; its message is the last line gog
;;       printed, or the message of the "error" member of its JSON: any such
;;       member that is not null fails the read), gog's exit code (#f when it
;;       did not exit), the API's error code ("error": {"code": n}, else #f),
;;       all gog printed about it (stderr, else stdout; at most 4000
;;       characters; #f for a failure of its own, as a timeout), and its
;;       kind, read from the last line, else from all of the output:
;;         missing         gog is not installed where the handle says
;;         timeout         a read ran out of time
;;         parse           a read printed something that is no JSON
;;         auth            no login, an expired or revoked token (exit 4,
;;                         401, invalid_grant, ...)
;;         setup           the API is not enabled or the scopes are missing
;;         forbidden       403, permission denied
;;         rate-limited    429, rate limit, quota (exit 7)
;;         not-found       404, not found
;;         invalid         a write gog or the API refused as malformed
;;                         (exit 2, 400, invalid)
;;         too-large       a download past its cap
;;         unknown-outcome a write that failed unclearly or ran out of time:
;;                         it may have happened (gog-error-exit is #f when
;;                         it ran out of time)
;;         transient       any other failure of a read
;;       A failed write is one of these but timeout, parse and transient;
;;       every kind but unknown-outcome means it did not happen.
;;
;; Runs programs: not for sandboxed scripts. Needs bin/creme's (creme
;; process); icecreme has no gog-specific support.
;; ===========================================================================
(define-library (creme google gog)
  (export make-gog gog? gog-path gog-account gog-timeout
          gog-read gog-read-all gog-write gog-write-all gog-download gog-retry gog-accounts gog-account-with
          gog-error? gog-error-kind gog-error-exit gog-error-code gog-error-output)
  (import (scheme base) (scheme char) (scheme file) (scheme process-context)
          (creme command) (creme data) (creme string) (creme extra) (creme file) (creme process))
  (begin
    (define-record-type <gog>
      (gog-raw path account timeout)
      gog?
      (path gog-path)
      (account gog-account)
      (timeout gog-timeout))

    (define (default-path)
      (let ((p (get-environment-variable "GOG_PATH")))
        (cond ((and p (not (string=? p ""))) p)
              ((file-exists? "/opt/homebrew/bin/gog") "/opt/homebrew/bin/gog")
              (else "gog"))))

    (define (make-gog . opts)
      (gog-raw (option-ref opts 'path (default-path)) (option-ref opts 'account #f) (option-ref opts 'timeout 120)))

    ;; ---- errors ---------------------------------------------------------------

    ;; irritants: gog-error, the kind, gog's exit code (#f when it did not exit: a timeout, gog missing), the API's
    ;; error code from gog's JSON (#f when it printed none)
    ;; codes: gog's exit code, the API's error code, all gog printed (each #f when not known)
    (define (gog-fail message kind . codes)
      (define (nth n) (and (> (length codes) n) (list-ref codes n)))
      (error (string-take message 400) 'gog-error kind (nth 0) (nth 1) (let ((o (nth 2))) (and o (string-take o 4000)))))

    (define (gog-error? e)
      (and (error-object? e)
           (let ((irritants (error-object-irritants e)))
             (and (pair? irritants) (eq? (car irritants) 'gog-error) (pair? (cdr irritants))))))

    (define (gog-error-kind e) (and (gog-error? e) (cadr (error-object-irritants e))))
    (define (gog-irritant e n)
      (and (gog-error? e) (let ((irritants (error-object-irritants e))) (and (> (length irritants) n) (list-ref irritants n)))))
    (define (gog-error-exit e) (gog-irritant e 2))
    (define (gog-error-code e) (gog-irritant e 3))
    (define (gog-error-output e) (gog-irritant e 4))

    (define (has-any? low words) (any (lambda (w) (string-contains? low w)) words))

    ;; what gog's message and exit code say; write? for a write, where an unclear failure may have happened
    (define (kind-of message code write?)
      (let ((low (string-downcase message)))
        (cond ((or (eqv? code 7) (has-any? low '("429" "ratelimit" "rate limit" "quota"))) 'rate-limited)
              ((or (eqv? code 4)
                   (has-any? low '("401" "invalid_grant" "unauthorized" "unauthenticated" "expired or revoked"
                                   "keyring" "no token")))
               'auth)
              ((has-any? low '("has not been used in project" "is disabled" "accessnotconfigured" "insufficient"))
               'setup)
              ((has-any? low '("403" "permission" "forbidden")) 'forbidden)
              ((has-any? low '("404" "not found")) 'not-found)
              ((and write? (or (eqv? code 2) (has-any? low '("400" "invalid")))) 'invalid)
              (write? 'unknown-outcome)
              (else 'transient))))

    ;; what gog printed about a failure: stderr, or stdout when stderr is empty
    (define (failure-output r)
      (let ((err (string-trim (ref r 'stderr))))
        (if (string=? err "") (string-trim (ref r 'stdout)) err)))

    ;; its last line, the message
    (define (last-line r)
      (let ((lines (string-lines (failure-output r))))
        (and (pair? lines) (string-take (last lines) 300))))

    ;; a failed run's kind: from the last line, or from all of the output when that line names nothing specific
    ;; (an "invalid_grant" two lines up)
    (define (failure-kind r message write?)
      (let ((kind (kind-of message (ref r 'exit) write?)))
        (if (memq kind '(transient unknown-outcome))
            (kind-of (failure-output r) (ref r 'exit) write?)
            kind)))

    ;; the program could not start because it is not there (a missing TMPDIR or working directory says
    ;; "No such file" too, and is not this)
    (define (missing-program? e gog)
      (and (error-object? e) (not (gog-error? e)) (string-contains? (error-object-message e) "No such file")
           (not (file-exists? (gog-path gog)))))

    (define (missing gog) (gog-fail (string-append "gog not found at " (gog-path gog)) 'missing))

    (define (first-words args)
      (string-join (let loop ((xs args) (n 0)) (if (or (null? xs) (= n 3)) '() (cons (car xs) (loop (cdr xs) (+ n 1)))))
                   " "))

    ;; ---- running gog ----------------------------------------------------------

    (define read-flags '("--json" "--readonly" "--gmail-no-send" "--no-input" "--color=never"))

    (define (account-args gog) (if (gog-account gog) (list "--account" (gog-account gog)) '()))

    (define (read-argv gog args json?)
      (append args (if json? read-flags (cdr read-flags)) (account-args gog)))

    (define (parse-output text exact?)
      (if (string=? (string-trim text) "")
          'empty
          (guard (e (#t 'invalid)) (if exact? (json->data text 'exact) (json->data text)))))

    (define (json-object? x)
      (and (pair? x) (every (lambda (e) (and (pair? e) (symbol? (car e)))) x)))

    ;; a read's result -> its data, or a gog error raised
    (define (read-result r args timeout exact? . empty-ok)
      (when (ref r 'timed-out)
        (gog-fail (string-append "gog " (first-words args) " timed out after " (number->string timeout) "s") 'timeout))
      (let* ((code (ref r 'exit))
             (data (parse-output (ref r 'stdout) exact?))
             (entry (and (json-object? data) (assq 'error data)))
             (err (and entry (cdr entry))))
        (cond ((and entry err (not (eof-object? err))) ; an error member that is not null: an object, a text, {}
               (let* ((m (cond ((string? err) err) ((json-object? err) (ref err 'message)) (else #f)))
                      (message (if (and (string? m) (not (string=? m ""))) m "gog error"))
                      (api-code (and (json-object? err) (exact-integer? (ref err 'code)) (ref err 'code))))
                 (gog-fail message (kind-of message code #f) code api-code (failure-output r))))
              ((not (eqv? code 0))
               (let ((message (or (last-line r) (string-append "gog exited " (number->string code)))))
                 (gog-fail message (failure-kind r message #f) code #f (failure-output r))))
              ((and (eq? data 'empty) (or (null? empty-ok) (car empty-ok))) #f)
              ((eq? data 'empty) (gog-fail (string-append "gog " (first-words args) " returned nothing") 'parse))
              ((eq? data 'invalid) (gog-fail (string-append "gog " (first-words args) " returned no JSON") 'parse))
              (else data))))

    (define (gog-read gog args . opts)
      (let ((timeout (option-ref opts 'timeout (gog-timeout gog))))
        (read-result (guard (e ((missing-program? e gog) (missing gog)))
                       (command-run (gog-path gog) (read-argv gog args (option-ref opts 'json #t)) 'timeout timeout))
                     args timeout (option-ref opts 'exact #f) (option-ref opts 'empty-ok #t))))

    (define (gog-read-all gog requests . opts)
      (let ((workers (option-ref opts 'workers 6))
            (timeout (option-ref opts 'timeout (gog-timeout gog)))
            (exact? (option-ref opts 'exact #f))
            (empty-ok? (option-ref opts 'empty-ok #t)))
        (let loop ((requests requests) (out '()))
          (if (null? requests)
              (reverse out)
              (let* ((batch (take requests (min workers (length requests))))
                     (results (guard (e ((missing-program? e gog)
                                         (map (lambda (args) (guard (e (#t e)) (missing gog))) batch)))
                                (command-run-all (map (lambda (args) (list (gog-path gog) (read-argv gog args #t) 'timeout timeout))
                                                      batch)))))
                (loop (drop requests (length batch))
                      (append (reverse (map (lambda (r args)
                                              (if (error-object? r)
                                                  r
                                                  (guard (e ((gog-error? e) e)) (read-result r args timeout exact? empty-ok?))))
                                            results batch))
                              out)))))))

    ;; a write's command: (path argv 'timeout t 'env alist), for command-run
    (define (write-command gog args opts who)
      (let* ((allow (or (option-ref opts 'allow #f) (error (string-append who ": 'allow names the commands to enable") args)))
             (send? (option-ref opts 'gmail-send #f))
             (env (list (cons "GOG_READONLY" #f) (cons "GOG_ENABLE_COMMANDS" #f)
                        (cons "GOG_ENABLE_COMMANDS_EXACT" allow) (cons "GOG_GMAIL_NO_SEND" (if send? #f "1"))))
             (argv (append args (list "--json" "--no-input" "--color=never" (string-append "--enable-commands-exact=" allow))
                           (if send? '() '("--gmail-no-send"))
                           (account-args gog))))
        (list (gog-path gog) argv 'timeout (option-ref opts 'timeout (gog-timeout gog)) 'env env)))

    (define (gog-write gog args . opts)
      (let ((command (write-command gog args opts "gog-write")))
        (write-result (guard (e ((missing-program? e gog) (missing gog))) (apply command-run command))
                      args (option-ref opts 'timeout (gog-timeout gog)) (option-ref opts 'exact #f))))

    (define (gog-write-all gog requests . opts)
      (let ((workers (option-ref opts 'workers 6))
            (timeout (option-ref opts 'timeout (gog-timeout gog)))
            (exact? (option-ref opts 'exact #f)))
        (let loop ((requests requests) (out '()))
          (if (null? requests)
              (reverse out)
              (let* ((batch (take requests (min workers (length requests))))
                     (results (guard (e ((missing-program? e gog)
                                         (map (lambda (args) (guard (e (#t e)) (missing gog))) batch)))
                                (command-run-all (map (lambda (args) (write-command gog args opts "gog-write-all")) batch)))))
                (loop (drop requests (length batch))
                      (append (reverse (map (lambda (r args)
                                              (if (error-object? r)
                                                  r
                                                  (guard (e ((gog-error? e) e)) (write-result r args timeout exact?))))
                                            results batch))
                              out)))))))

    ;; a finished write -> its output, or a gog error raised
    (define (write-result r args timeout exact?)
      (cond ((ref r 'timed-out)
             (gog-fail (string-append "gog " (first-words args) " timed out after " (number->string timeout) "s")
                       'unknown-outcome))
            ((not (eqv? (ref r 'exit) 0))
             (let ((message (or (last-line r) (string-append "gog exited " (number->string (ref r 'exit))))))
               (gog-fail message (failure-kind r message #t) (ref r 'exit) #f (failure-output r))))
            (else (let ((data (parse-output (ref r 'stdout) exact?)))
                    (case data
                      ((empty) #f)
                      ((invalid) (string-replace (string-trim (ref r 'stdout)) "\r\n" "\n")) ; text, not JSON
                      (else data))))))

    (define (gog-download gog args path . opts)
      (let* ((stdout? (option-ref opts 'stdout #f))
             (json? (and (not stdout?) (option-ref opts 'json #f)))
             (cap (option-ref opts 'max-bytes #f))
             (timeout (option-ref opts 'timeout (gog-timeout gog)))
             (argv (read-argv gog args json?))
             (too-large (lambda ()
                          (gog-fail (string-append "larger than " (number->string cap) " bytes") 'too-large)))
             (r (guard (e ((missing-program? e gog) (missing gog)))
                  (if stdout?
                      (apply command-run (gog-path gog) argv 'timeout timeout 'output path
                             (if cap (list 'max-bytes cap) '()))
                      (command-run (gog-path gog) argv 'timeout timeout)))))
        (when (ref r 'too-large) (too-large))
        (let ((data (if json?
                        (read-result r args timeout (option-ref opts 'exact #f))
                        (begin (when (ref r 'timed-out)
                                 (gog-fail (string-append "gog " (first-words args) " timed out after "
                                                          (number->string timeout) "s")
                                           'timeout))
                               (unless (eqv? (ref r 'exit) 0)
                                 (let ((message (or (last-line r)
                                                    (string-append "gog exited " (number->string (ref r 'exit))))))
                                   (gog-fail message (failure-kind r message #f) (ref r 'exit) #f (failure-output r))))
                               #t))))
          (when (and cap (file-exists? path) (> (file-size path) cap)) (too-large))
          (or data #t))))

    (define (gog-retry thunk . opts)
      (let ((tries (option-ref opts 'tries 3))
            (wait (let ((w (option-ref opts 'wait 25))) (if (procedure? w) w (lambda (n) w))))
            (again? (option-ref opts 'when (lambda (e) (eq? (gog-error-kind e) 'rate-limited)))))
        (let loop ((n 1))
          (guard (e ((and (< n tries) (again? e))
                     (sleep! (wait n))
                     (loop (+ n 1))))
            (thunk)))))

    (define (gog-accounts gog)
      (let ((data (gog-read gog '("auth" "list"))))
        (or (and (json-object? data) (let ((a (ref data 'accounts))) (and (list? a) a))) '())))

    (define (gog-account-with gog scope . email)
      (let* ((wanted (and (pair? email) (car email)))
             (accounts (gog-accounts gog))
             (email-of (lambda (a) (let ((e (ref a 'email))) (if (string? e) e "")))))
        (let loop ((as accounts))
          (cond ((null? as)
                 (values (or wanted (and (pair? accounts) (email-of (car accounts)))) #f))
                ((and wanted (not (string=? (string-downcase (email-of (car as))) (string-downcase wanted))))
                 (loop (cdr as)))
                ((let ((scopes (ref (car as) 'scopes)))
                   (and (list? scopes) (any (lambda (s) (and (string? s) (string-contains? s scope))) scopes)))
                 (values (email-of (car as)) #t))
                (else (loop (cdr as)))))))))
