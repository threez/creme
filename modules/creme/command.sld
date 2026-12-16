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
;;       -> ((exit . CODE) (stdout . TEXT) (stderr . TEXT) (timed-out . BOOL))
;;          CODE is the exit code, negative for a signal (-15: killed).
;;   (command-run-all (list (list cmd args 'option value ...) ...))
;;       starts them all, then waits for each: the results in the same order.
;;       Each has its own options, timeout included.
;;   (command-ok? result)   exit 0, in time
;;   (command-data result)  its stdout read as JSON plain data (see
;;                          (creme data)), or #f when that is not JSON;
;;                          (command-data result 'exact) reads it as
;;                          (json->data text 'exact) does
;;
;; Output goes to temporary files, not pipes, so a program that prints a
;; lot never blocks, and a child it leaves running cannot keep us waiting.
;; ===========================================================================

(define-library (creme command)
  (import (scheme base) (scheme cxr) (creme process) (creme file) (creme tempfile) (creme time) (creme data))
  (export command-run command-run-all command-ok? command-data)
  (begin
    (define (option opts key default)
      (cond ((or (null? opts) (null? (cdr opts))) default)
            ((eq? (car opts) key) (cadr opts))
            (else (option (cddr opts) key default))))

    (define (scratch)
      (let ((t (make-tempfile "creme-command")))
        (tempfile-close! t)
        t))

    ;; A started command: its pid, its two output files and its deadline.
    (define-record-type <job>
      (make-job pid out err deadline)
      job?
      (pid job-pid)
      (out job-out)
      (err job-err)
      (deadline job-deadline))

    (define (start cmd args opts)
      (let* ((out (scratch))
             (err (scratch))
             (env (option opts 'env #f))
             (dir (option opts 'chdir #f))
             (timeout (option opts 'timeout #f))
             (spawn-opts (append (list 'stdout (tempfile-path out) 'stderr (tempfile-path err))
                                 (if env (list 'env env) '())
                                 (if dir (list 'chdir dir) '())))
             (pid (guard (e (#t (tempfile-unlink! out) (tempfile-unlink! err)
                                (error (if (error-object? e) (error-object-message e) "cannot start") cmd)))
                    (apply process-spawn cmd args spawn-opts))))
        (make-job pid out err (and timeout (+ (current-time) timeout)))))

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

    ;; Waits for one job: polls, so the deadline holds even when the program
    ;; never ends by itself.
    (define (finish job)
      (let loop ()
        (cond ((not (process-alive? (job-pid job)))
               (result job (process-wait! (job-pid job)) #f))
              ((and (job-deadline job) (>= (current-time) (job-deadline job)))
               (stop! (job-pid job))
               (result job (process-wait! (job-pid job)) #t))
              (else (sleep-ms! 50) (loop)))))

    (define (result job code timed-out)
      (list (cons 'exit code)
            (cons 'stdout (read-and-remove (job-out job)))
            (cons 'stderr (read-and-remove (job-err job)))
            (cons 'timed-out timed-out)))

    (define (command-run cmd args . opts)
      (finish (start cmd args opts)))

    (define (command-run-all commands)
      (let ((jobs (map (lambda (c) (start (car c) (cadr c) (cddr c))) commands)))
        (map finish jobs)))

    (define (command-ok? r)
      (and (eqv? (ref r 'exit) 0) (not (ref r 'timed-out))))

    (define (command-data r . mode)
      (guard (e (#t #f))
        (apply json->data (ref r 'stdout) mode)))))
