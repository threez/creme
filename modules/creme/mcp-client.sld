;; ===========================================================================
;; (creme mcp-client): a client for an MCP server that speaks JSON-RPC over
;; stdio (one JSON message per line), the way Claude Code starts one.
;;
;;   (mcp-connect command args 'option value ...)
;;       starts the server and initializes the session (initialize, then
;;       notifications/initialized). Options:
;;         'timeout SECONDS   how long one request may take (120)
;;         'env ALIST         extra environment, as for (creme command)
;;         'client-name NAME  the clientInfo name sent (creme)
;;       -> a client; raises an mcp error when the server cannot be
;;          started or does not answer.
;;   (mcp-request client method params)
;;       one JSON-RPC request; its result as plain data (see (creme data)).
;;       Raises an mcp error on an error answer, a timeout, or when the
;;       server exits. Notifications and other answers are skipped.
;;   (mcp-tools client)          the server's tools (tools/list)
;;   (mcp-call client name arguments)
;;       calls a tool (arguments: an alist, '() for none, sent as {}) and gives its
;;       result: the structured content when there is one; else the text
;;       content read as JSON, or the text itself when it is not JSON. A
;;       structured content that only wraps JSON text, {"result": "<json>"},
;;       counts as that text. A tool error (isError) raises an mcp error
;;       "NAME: <text>".
;;   (mcp-close client)          closes its stdin and stops the server
;;                               (SIGTERM, then SIGKILL after 5 seconds)
;;   (mcp-error? e)              an error raised here; (error-object-message
;;                               e) says what happened
;;
;; Nothing the server writes to stderr is kept.
;; ===========================================================================

(define-library (creme mcp-client)
  (import (scheme base) (creme data) (creme process) (creme time) (creme string))
  (export mcp-connect mcp-request mcp-tools mcp-call mcp-close mcp-error?)
  (begin
    (define-record-type <mcp-client>
      (make-client pid timeout next-id)
      mcp-client?
      (pid client-pid)
      (timeout client-timeout)
      (next-id client-next-id set-client-next-id!))

    (define (option opts key default)
      (cond ((or (null? opts) (null? (cdr opts))) default)
            ((eq? (car opts) key) (cadr opts))
            (else (option (cddr opts) key default))))

    (define (mcp-error message) (error message 'mcp-error))
    (define (mcp-error? e)
      (and (error-object? e)
           (let ((irritants (error-object-irritants e)))
             (and (pair? irritants) (eq? (car irritants) 'mcp-error)))))

    (define (send client message)
      (process-write-line! (client-pid client) (data->json message)))

    (define (number->text n)
      (number->string (if (and (exact? n) (integer? n)) n (exact (round n)))))

    ;; The answer to request `id`, read until `deadline` (seconds since the
    ;; epoch); other messages are skipped.
    (define (answer client method id deadline)
      (let loop ()
        (let ((left (- deadline (current-time))))
          (when (<= left 0)
            (mcp-error (string-append method ": timed out after " (number->text (client-timeout client)) "s")))
          (let ((line (process-read-line (client-pid client) left)))
            (cond ((not line)
                   (mcp-error (string-append method ": timed out after " (number->text (client-timeout client)) "s")))
                  ((eof-object? line) (mcp-error (string-append method ": server exited")))
                  (else
                   (let ((message (guard (e (#t #f)) (json->data (string-trim line)))))
                     (cond ((not (and (pair? message) (equal? (ref message 'id) id))) (loop))
                           ((ref message 'error)
                            => (lambda (err)
                                 (mcp-error (string-append method ": "
                                                           (let ((m (and (pair? err) (ref err 'message))))
                                                             (if (string? m) m (data->json err)))))))
                           (else (ref message 'result))))))))))

    (define (mcp-request client method params)
      (let ((id (+ (client-next-id client) 1)))
        (set-client-next-id! client id)
        (send client (list (cons 'jsonrpc "2.0") (cons 'id id) (cons 'method method) (cons 'params params)))
        (answer client method id (+ (current-time) (client-timeout client)))))

    (define (mcp-connect command args . opts)
      (let* ((pid (guard (e ((error-object? e)
                             (mcp-error (string-append "MCP server not found: " command))))
                    (process-spawn command args 'stdin 'keep-open 'stdout 'pipe 'stderr "/dev/null"
                                   'env (option opts 'env '()))))
             (client (make-client pid (option opts 'timeout 120) 0)))
        (mcp-request client "initialize"
                     (list (cons 'protocolVersion "2024-11-05") (cons 'capabilities json-empty-object)
                           (cons 'clientInfo (list (cons 'name (option opts 'client-name "creme"))
                                                   (cons 'version "0.1")))))
        (send client (list (cons 'jsonrpc "2.0") (cons 'method "notifications/initialized")))
        client))

    (define (mcp-tools client)
      (or (ref (mcp-request client "tools/list" json-empty-object) 'tools) '()))

    (define (text-of result)
      (string-join (map (lambda (c) (or (ref c 'text) ""))
                        (filter-list (lambda (c) (equal? (ref c 'type) "text")) (or (ref result 'content) '())))
                   "\n"))

    (define (filter-list keep? xs)
      (cond ((null? xs) '())
            ((keep? (car xs)) (cons (car xs) (filter-list keep? (cdr xs))))
            (else (filter-list keep? (cdr xs)))))

    (define (only-result? sc)
      (and (pair? sc) (null? (cdr sc)) (pair? (car sc)) (eq? (caar sc) 'result) (string? (cdar sc))))

    (define (mcp-call client name arguments)
      (let* ((result (or (mcp-request client "tools/call" (list (cons 'name name)
                                                                      (cons 'arguments (if (null? arguments) json-empty-object arguments)))) '()))
             (text (text-of result))
             (sc (assq 'structuredContent result)))
        (when (ref result 'isError)
          (mcp-error (string-append name ": " (if (> (string-length text) 1500) (substring text 0 1500) text))))
        (cond ((and sc (only-result? (cdr sc))) (parse-or-text (cdr (car (cdr sc)))))
              ((and sc (cdr sc)) (cdr sc))
              (else (parse-or-text text)))))

    (define (parse-or-text text)
      (guard (e (#t text)) (json->data text)))

    ;; Closes its stdin and asks it to stop (SIGTERM); one that is still
    ;; running 5 seconds later is killed (SIGKILL), so a server that ignores
    ;; SIGTERM cannot hang the caller.
    (define (mcp-close client)
      (let ((pid (client-pid client)))
        (guard (e (#t #f)) (process-close-input! pid))
        (guard (e (#t #f)) (process-kill! pid))
        (let wait ((ms 0))
          (when (and (< ms 5000) (process-alive? pid))
            (sleep-ms! 50)
            (wait (+ ms 50))))
        (guard (e (#t #f)) (process-kill! pid 'signal 'kill))
        (guard (e (#t #f)) (process-wait! pid))
        #t))))
