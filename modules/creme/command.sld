;; ===========================================================================
;; (creme command): run programs and get what they printed, with a time
;; limit, one or several at once.
;;
;;   (command-run cmd args 'option value ...)
;;       runs cmd with the list of string args and waits for it. Options:
;;         'timeout SECONDS   kill it (TERM, then KILL) after this long
;;         'env ALIST         extra environment, (("NAME" . "value") ...);
;;                            ("NAME" . #f) removes NAME
;;         'chdir DIR         its working directory
;;         'input DATA        its stdin: a string (as UTF-8) or a
;;                            bytevector; without it, stdin is empty
;;         'output PATH       its stdout goes to the file PATH (made, or
;;                            emptied) instead of into the result, whose
;;                            stdout is then ""
;;         'max-bytes N       stop it (TERM, then KILL) once its stdout
;;                            holds more than N bytes. The result then
;;                            has the key too-large (#t when it was
;;                            stopped for that, its stdout then not read
;;                            and ""); without the option it has no such
;;                            key
;;         'check #t          raise a command failure (below) unless it
;;                            exits 0, in time and within max-bytes
;;       -> ((exit . CODE) (stdout . TEXT) (stderr . TEXT) (timed-out . BOOL))
;;          CODE is the exit code, negative for a signal (-15: killed).
;;   (command-run-all (list (list cmd args 'option value ...) ...))
;;       starts them all, then waits for each: the results in the same order.
;;       Each has its own options, timeout and check included; a check
;;       raises only once all of them have ended.
;;   (command-ok? result)   exit 0, in time, not too large
;;   (command-data result)  its stdout read as JSON plain data (see
;;                          (creme data)), or #f when that is not JSON;
;;                          (command-data result 'exact) reads it as
;;                          (json->data text 'exact) does
;;   (command-failure? e)   e is what 'check raised: an error object whose
;;                          message is "CMD: exit 3: <the end of its
;;                          stderr, else of its stdout>" ("CMD: timed out",
;;                          "CMD: printed too much")
;;   (command-failure-result e)
;;                          the result of that run, as command-run gives it
;;
;; Output goes to temporary files, not pipes, so a program that prints a
;; lot never blocks, and a child it leaves running cannot keep us waiting.
;; ===========================================================================

(define-library (creme command)
  (import (scheme base) (only (creme extra) option-ref) (scheme cxr) (creme process) (creme file) (creme tempfile)
          (creme time) (creme data) (creme string))
  (export command-run command-run-all command-ok? command-data command-failure? command-failure-result)
  (begin
    (define (scratch)
      (let ((t (make-tempfile "creme-command")))
        (tempfile-close! t)
        t))

    ;; Its stdin: a temporary file with data, which the child keeps open once started.
    (define (input-file data)
      (let ((t (make-tempfile "creme-command-in")))
        (if (bytevector? data)
            (begin (tempfile-close! t)
                   (call-with-port (open-binary-output-file (tempfile-path t)) (lambda (p) (write-bytevector data p))))
            (begin (write-string data (tempfile-port t))
                   (tempfile-close! t)))
        t))

    ;; A started command: its name and pid, its stdout file (out is #f when 'output named the file), its stderr
    ;; file, its deadline, byte cap and check.
    (define-record-type <job>
      (make-job cmd pid out out-path err deadline max-bytes check?)
      job?
      (cmd job-cmd)
      (pid job-pid)
      (out job-out)
      (out-path job-out-path)
      (err job-err)
      (deadline job-deadline)
      (max-bytes job-max-bytes)
      (check? job-check?))

    (define (start cmd args opts)
      (let* ((path (option-ref opts 'output))
             (out (and (not path) (scratch)))
             (err (scratch))
             (input (option-ref opts 'input))
             (in (and input (input-file input)))
             (env (option-ref opts 'env))
             (dir (option-ref opts 'chdir))
             (timeout (option-ref opts 'timeout))
             (spawn-opts (append (list 'stdout (or path (tempfile-path out)) 'stderr (tempfile-path err))
                                 (if in (list 'stdin (tempfile-path in)) '())
                                 (if env (list 'env env) '())
                                 (if dir (list 'chdir dir) '())))
             (pid (guard (e (#t (for-each (lambda (t) (when t (tempfile-unlink! t))) (list out err in))
                                (error (if (error-object? e) (error-object-message e) "cannot start") cmd)))
                    (apply process-spawn cmd args spawn-opts))))
        (when in (tempfile-unlink! in))
        (make-job cmd pid out (or path (tempfile-path out)) err (and timeout (+ (current-time) timeout))
                  (option-ref opts 'max-bytes) (option-ref opts 'check))))

    (define (stop! pid)
      (process-kill! pid)
      (let loop ((tries 0))
        (when (and (process-alive? pid) (< tries 50))
          (sleep-ms! 100)
          (loop (+ tries 1))))
      (when (process-alive? pid)
        (process-kill! pid 'signal 'kill)))

    (define (read-and-remove t)
      (let ((text (if (file-exists? (tempfile-path t)) (file-read (tempfile-path t)) "")))
        (tempfile-unlink! t)
        text))

    (define (too-large? job)
      (and (job-max-bytes job)
           (file-exists? (job-out-path job))
           (> (file-size (job-out-path job)) (job-max-bytes job))))

    ;; Waits for one job: polls, so the deadline and the byte cap hold even when the program never ends by itself.
    (define (finish job)
      (let loop ()
        (cond ((not (process-alive? (job-pid job)))
               (result job (process-wait! (job-pid job)) #f (too-large? job)))
              ((and (job-deadline job) (>= (current-time) (job-deadline job)))
               (stop! (job-pid job))
               (result job (process-wait! (job-pid job)) #t (too-large? job)))
              ((too-large? job)
               (stop! (job-pid job))
               (result job (process-wait! (job-pid job)) #f #t))
              (else (sleep-ms! 50) (loop)))))

    (define (result job code timed-out too-large)
      (let ((stdout (cond ((not (job-out job)) "")
                          (too-large (tempfile-unlink! (job-out job)) "")
                          (else (read-and-remove (job-out job))))))
        (append (list (cons 'exit code)
                      (cons 'stdout stdout)
                      (cons 'stderr (read-and-remove (job-err job)))
                      (cons 'timed-out timed-out))
                (if (job-max-bytes job) (list (cons 'too-large too-large)) '()))))

    (define (tail text n)
      (let ((t (string-trim text)))
        (if (> (string-length t) n) (string-append "..." (string-take-right t n)) t)))

    (define (failure-message cmd r)
      (let ((why (tail (if (string=? (string-trim (ref r 'stderr)) "") (ref r 'stdout) (ref r 'stderr)) 400)))
        (string-append cmd ": "
                       (cond ((ref r 'timed-out) "timed out")
                             ((ref r 'too-large) "printed too much")
                             (else (string-append "exit " (number->string (ref r 'exit)))))
                       (if (string=? why "") "" (string-append ": " why)))))

    (define (checked job r)
      (if (and (job-check? job) (not (command-ok? r)))
          (error (failure-message (job-cmd job) r) 'command-failure r)
          r))

    (define (command-failure? e)
      (and (error-object? e)
           (let ((irritants (error-object-irritants e)))
             (and (pair? irritants) (eq? (car irritants) 'command-failure) (pair? (cdr irritants))))))

    (define (command-failure-result e)
      (and (command-failure? e) (cadr (error-object-irritants e))))

    (define (command-run cmd args . opts)
      (let ((job (start cmd args opts)))
        (checked job (finish job))))

    (define (command-run-all commands)
      (let* ((jobs (map (lambda (c) (start (car c) (cadr c) (cddr c))) commands))
             (results (map finish jobs)))
        (map checked jobs results)))

    (define (command-ok? r)
      (and (eqv? (ref r 'exit) 0) (not (ref r 'timed-out)) (not (ref r 'too-large))))

    (define (command-data r . mode)
      (guard (e (#t #f))
        (apply json->data (ref r 'stdout) mode)))))
