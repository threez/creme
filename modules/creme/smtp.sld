;; ===========================================================================
;; (creme smtp): an SMTP client (RFC 5321) over (creme socket), for sending
;; a finished message: TLS (implicit, or STARTTLS, which is then required),
;; AUTH, MAIL FROM, RCPT TO, DATA.
;;
;;   (smtp-connect host port ['tls #t] ['timeout seconds] ['ca-file path]
;;                 ['helo name])
;;       a session, the greeting read and EHLO said (HELO when EHLO is
;;       refused). TLS: 'tls #t is implicit TLS (the default on port 465);
;;       otherwise STARTTLS is required, unless 'tls 'none (tests and local
;;       relays only): a server that does not offer it is refused. The host
;;       name is checked against the certificate (system CAs, or only
;;       ca-file). 'timeout (default 60) bounds connecting and every read and
;;       write; 'helo defaults to "localhost".
;;   (smtp-extensions s)     the EHLO keywords and their arguments, upper
;;                           case: (("AUTH" "PLAIN" "LOGIN") ("SIZE" "1000")
;;                           ...)
;;   (smtp-login s user password)
;;       AUTH PLAIN, else AUTH LOGIN (whichever the server offers, in that
;;       order; the next one is tried when one is refused; both with the
;;       initial response). Refused: an smtp-error of kind auth with the
;;       last reply.
;;   (smtp-send s from recipients message)
;;       MAIL FROM:<from> (with SIZE= when the server announces SIZE), RCPT
;;       TO:<r> for each recipient, DATA: the message (a bytevector, or a
;;       string sent as UTF-8) with its line ends made CRLF and lines that
;;       start with "." doubled. -> the refused recipients, as
;;       ((recipient code . text) ...), '() when all were taken. Raises an
;;       smtp-error of kind sender (MAIL refused), recipients (every RCPT
;;       refused) or data (DATA, or the message, refused).
;;   (smtp-quit s)           QUIT, then the connection is closed; never
;;                           raises
;;
;; Errors: (smtp-error? e), (smtp-error-kind e), (smtp-error-message e),
;; (smtp-error-code e) (#f when no reply was involved), and for kind
;; recipients (smtp-error-refused e): every recipient with its reply, as
;; smtp-send returns them. Kinds: connect,
;; tls, timeout, closed, io (from (creme socket); tls also for a missing
;; STARTTLS), protocol (no greeting, an answer that is not SMTP), refused
;; (the greeting or EHLO was not 2xx), auth, sender, recipients, data.
;;
;; Not covered: CRAM-MD5 and XOAUTH2, pipelining, BDAT/CHUNKING, DSN, the
;; SMTPUTF8 extension (addresses must be ASCII).
;; ===========================================================================

(define-library (creme smtp)
  (export smtp-connect smtp-extensions smtp-login smtp-send smtp-quit
          smtp-error? smtp-error-kind smtp-error-message smtp-error-code smtp-error-refused)
  (import (scheme base) (scheme char) (scheme cxr)
          (creme string) (creme regex) (creme extra) (creme socket) (creme digest))
  (begin
    (define-record-type <smtp-error>
      (make-smtp-error kind code message refused)
      smtp-error?
      (kind smtp-error-kind)
      (code smtp-error-code)
      (message smtp-error-message)
      (refused smtp-error-refused))

    (define (smtp-raise kind code message . refused)
      (raise (make-smtp-error kind code message (if (pair? refused) (car refused) '()))))

    (define (with-socket thunk)
      (guard (e ((socket-error? e) (smtp-raise (socket-error-kind e) #f (error-object-message e))))
        (thunk)))

    (define (option opts key default)
      (cond ((or (null? opts) (null? (cdr opts))) default)
            ((eq? (car opts) key) (cadr opts))
            (else (option (cddr opts) key default))))

    (define-record-type <smtp-session>
      (make-session socket extensions helo)
      smtp-session?
      (socket session-socket)
      (extensions smtp-extensions set-session-extensions!)
      (helo session-helo))

    (define reply-rx (regexp "^([0-9]{3})([ -]?)(.*?)\r?\n?\\z"))

    ;; The next reply -> (code . text), text its lines joined with "\n".
    (define (read-reply s)
      (let loop ((lines '()))
        (let ((bv (with-socket (lambda () (socket-read-line (session-socket s))))))
          (when (eof-object? bv)
            (smtp-raise 'closed #f "the server closed the connection"))
          (let* ((line (let ((t (guard (e (#t #f)) (utf8->string bv))))
                         (or t (list->string (map integer->char (bytevector->list bv))))))
                 (m (regexp-search reply-rx line)))
            (unless m (smtp-raise 'protocol #f (string-append "not an SMTP reply: " line)))
            (let ((lines (cons (cadddr m) lines)))
              (if (string=? (caddr m) "-")
                  (loop lines)
                  (cons (string->number (cadr m)) (string-join (reverse lines) "\n"))))))))

    (define (bytevector->list bv)
      (let loop ((i (- (bytevector-length bv) 1)) (out '()))
        (if (< i 0) out (loop (- i 1) (cons (bytevector-u8-ref bv i) out)))))

    (define (send s text)
      (with-socket (lambda () (socket-write (session-socket s) (if (bytevector? text) text (string->utf8 text))))))

    (define (command s text)
      (send s (string-append text "\r\n"))
      (read-reply s))

    (define (code-of r) (car r))
    (define (text-of r) (cdr r))

    (define (words s) (filter (lambda (w) (not (string=? w ""))) (regexp-split (regexp "\\s+") s)))

    ;; EHLO, else HELO -> the extensions ('() after HELO)
    (define (hello! s)
      (let ((r (command s (string-append "EHLO " (session-helo s)))))
        (if (= (code-of r) 250)
            (set-session-extensions! s (map (lambda (line) (map string-upcase (words line)))
                                            (cdr (string-split (text-of r) "\n"))))
            (let ((r (command s (string-append "HELO " (session-helo s)))))
              (unless (= (code-of r) 250) (smtp-raise 'refused (code-of r) (text-of r)))
              (set-session-extensions! s '())))))

    (define (extension s name) (assoc name (smtp-extensions s)))

    (define (smtp-connect host port . opts)
      (let* ((tls-opt (option opts 'tls (= port 465)))
             (implicit (eq? tls-opt #t))
             (timeout (option opts 'timeout 60))
             (ca-file (option opts 'ca-file #f))
             (sock (with-socket (lambda () (socket-connect host port 'tls implicit 'timeout timeout 'ca-file ca-file))))
             (s (make-session sock '() (option opts 'helo "localhost"))))
        (guard (e (#t (socket-close! sock) (raise e)))
          (let ((greeting (read-reply s)))
            (unless (= (code-of greeting) 220) (smtp-raise 'refused (code-of greeting) (text-of greeting))))
          (hello! s)
          (unless (or implicit (eq? tls-opt 'none))
            (unless (extension s "STARTTLS") (smtp-raise 'tls #f "the server does not offer STARTTLS"))
            (let ((r (command s "STARTTLS")))
              (unless (= (code-of r) 220) (smtp-raise 'tls (code-of r) (text-of r))))
            (with-socket (lambda () (socket-start-tls! sock 'ca-file ca-file)))
            (hello! s))
          s)))

    (define (b64 text) (base64-encode text))

    (define (smtp-login s user password)
      (let* ((offered (let ((a (extension s "AUTH"))) (if a (cdr a) '())))
             (methods (filter (lambda (m) (member m offered)) '("PLAIN" "LOGIN"))))
        (when (null? methods) (smtp-raise 'auth #f "the server offers no AUTH method this client knows"))
        (let loop ((methods methods) (last #f))
          (if (null? methods)
              (smtp-raise 'auth (code-of last) (text-of last))
              (let ((r (if (string=? (car methods) "PLAIN")
                           (command s (string-append "AUTH PLAIN " (b64 (string-append (string (integer->char 0)) user (string (integer->char 0)) password))))
                           (let ((r (command s (string-append "AUTH LOGIN " (b64 user)))))
                             (if (= (code-of r) 334) (command s (b64 password)) r)))))
                (if (memv (code-of r) '(235 503)) #t (loop (cdr methods) r)))))))

    ;; CRLF line ends, dot-stuffing, the final CRLF . CRLF
    (define (data-bytes message)
      (let* ((bv (if (bytevector? message) message (string->utf8 message)))
             (n (bytevector-length bv))
             (out (open-output-bytevector)))
        (let loop ((i 0) (line-start #t))
          (if (< i n)
              (let ((b (bytevector-u8-ref bv i)))
                (when (and line-start (= b 46)) (write-u8 46 out))
                (cond ((= b 13)
                       (write-u8 13 out) (write-u8 10 out)
                       (loop (if (and (< (+ i 1) n) (= (bytevector-u8-ref bv (+ i 1)) 10)) (+ i 2) (+ i 1)) #t))
                      ((= b 10) (write-u8 13 out) (write-u8 10 out) (loop (+ i 1) #t))
                      (else (write-u8 b out) (loop (+ i 1) #f))))
              (begin
                (unless (or (= n 0) line-start) (write-u8 13 out) (write-u8 10 out))
                (write-bytevector (string->utf8 ".\r\n") out))))
        (get-output-bytevector out)))

    (define (smtp-send s from recipients message)
      (let* ((data (data-bytes message))
             (size (if (extension s "SIZE") (string-append " SIZE=" (number->string (- (bytevector-length data) 3))) ""))
             (r (command s (string-append "MAIL FROM:<" from ">" size))))
        (unless (= (code-of r) 250)
          (command s "RSET")
          (smtp-raise 'sender (code-of r) (text-of r)))
        (let ((refused (filter-map (lambda (to)
                                     (let ((r (command s (string-append "RCPT TO:<" to ">"))))
                                       (and (not (memv (code-of r) '(250 251))) (cons to r))))
                                   recipients)))
          (when (= (length refused) (length recipients))
            (command s "RSET")
            (let ((last (cdr (car (reverse refused)))))
              (smtp-raise 'recipients (code-of last) (text-of last) refused)))
          (let ((r (command s "DATA")))
            (unless (= (code-of r) 354) (smtp-raise 'data (code-of r) (text-of r))))
          (send s data)
          (let ((r (read-reply s)))
            (unless (= (code-of r) 250)
              (command s "RSET")
              (smtp-raise 'data (code-of r) (text-of r))))
          refused)))

    (define (smtp-quit s)
      (guard (e (#t #f)) (command s "QUIT"))
      (guard (e (#t #f)) (socket-close! (session-socket s))))))
