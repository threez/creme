;; ===========================================================================
;; (creme socket): TCP connections, with TLS, for clients of line protocols
;; (IMAP, SMTP, ...). Native only (not in icecreme).
;;
;;   (socket-connect host port ['tls #t] ['timeout seconds] ['ca-file path])
;;       a connection; 'tls #t starts TLS at once (IMAPS, SMTPS). The host's
;;       name is checked against the server's certificate, which the
;;       system's CAs must vouch for, or only the CAs in ca-file when given.
;;       'timeout bounds connecting, and each read and write from then on.
;;   (socket-start-tls! conn ['ca-file path])
;;       TLS on a plain connection, for STARTTLS.
;;   (socket-read-line conn ['limit bytes])
;;       the next line as a bytevector, its CR LF or LF included (at most
;;       limit bytes, 1 MiB unless given); the eof object at the end.
;;   (socket-read-bytes conn n)
;;       n bytes (an IMAP literal); fewer only at the end; eof when none.
;;   (socket-write conn bytevector-or-string)   sends and flushes.
;;   (socket-set-timeout! conn seconds-or-#f)    #f: wait forever.
;;   (socket-close! conn)
;;   (socket-input-port conn) (socket-output-port conn)
;;       binary ports on the connection (they follow it into TLS).
;;   (socket? x) (socket-tls? conn)
;;
;; A failure raises an error object: (socket-error? e), (socket-error-kind e)
;; one of connect, timeout, tls, closed, io, and error-object-message the
;; system's text.
;; ===========================================================================

(define-library (creme socket)
  (import (scheme base) (creme builtin socket))
  (export socket-connect socket-start-tls! socket-read-line socket-read-bytes socket-write
          socket-set-timeout! socket-close! socket-input-port socket-output-port
          socket? socket-tls? socket-error? socket-error-kind)
  (begin
    (define (option opts key default)
      (cond ((or (null? opts) (null? (cdr opts))) default)
            ((eq? (car opts) key) (cadr opts))
            (else (option (cddr opts) key default))))

    (define (checked r)
      (if (and (vector? r) (= (vector-length r) 3) (eq? (vector-ref r 0) 'socket-error))
          (error (string-append "socket " (symbol->string (vector-ref r 1)) ": " (vector-ref r 2))
                 'socket-error (vector-ref r 1))
          r))

    (define (socket-error? e)
      (and (error-object? e)
           (let ((irritants (error-object-irritants e)))
             (and (pair? irritants) (eq? (car irritants) 'socket-error) (pair? (cdr irritants))))))

    (define (socket-error-kind e)
      (and (socket-error? e) (cadr (error-object-irritants e))))

    (define (socket-connect host port . opts)
      (checked (%socket-connect host port (option opts 'tls #f) (option opts 'timeout #f)
                                (option opts 'ca-file #f))))

    (define (socket-start-tls! conn . opts)
      (checked (%socket-start-tls conn (option opts 'ca-file #f)))
      (if #f #f))

    (define (socket-read-line conn . opts)
      (checked (%socket-read-line conn (option opts 'limit 1048576))))

    (define (socket-read-bytes conn n)
      (checked (%socket-read-bytes conn n)))

    (define (socket-write conn data)
      (checked (%socket-write conn data))
      (if #f #f))

    (define (socket-set-timeout! conn seconds)
      (%socket-set-timeout conn seconds)
      (if #f #f))

    (define (socket-close! conn)
      (%socket-close conn)
      (if #f #f))

    (define (socket-input-port conn) (car (%socket-ports conn)))
    (define (socket-output-port conn) (cdr (%socket-ports conn)))
    (define (socket-tls? conn) (%socket-tls? conn))))
