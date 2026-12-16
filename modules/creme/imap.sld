;; ===========================================================================
;; (creme imap): an IMAP4rev1 client (RFC 3501) over (creme socket): one
;; connection, commands one after the other, each answer read as it comes.
;;
;; Text and bytes. What the server sends is read as "byte strings": one
;; character per byte (Latin-1), so a literal keeps its exact bytes (a
;; message for (creme mime)'s parse-message) and string lengths are byte
;; counts. Commands are written as UTF-8.
;;
;; Connecting:
;;   (imap-connect host port ['tls #t] ['starttls #t] ['timeout seconds]
;;                 ['ca-file path])
;;       a session, the server's greeting read. TLS from the start unless
;;       'tls #f (port 143); 'starttls #t upgrades a plain connection
;;       (STARTTLS, then the capabilities are asked again). The host name is
;;       checked against the certificate (system CAs, or only ca-file).
;;       'timeout (default 30) bounds connecting and every read and write.
;;   (imap-greeting s)          the greeting line ("* OK ...")
;;   (imap-capabilities s)      the server's capabilities, upper case: from
;;                              the last CAPABILITY response or response
;;                              code, else a CAPABILITY command is sent
;;   (imap-login s user password)
;;       LOGIN; the result when OK. A password with CR, LF or non-ASCII
;;       characters goes as a literal. Refused: an imap-error, kind auth (NO)
;;       or bad (BAD), message the server's text. A LOGIN answer that names
;;       capabilities replaces the known ones, else they are asked again
;;       when needed.
;;   (imap-logout s)            LOGOUT, then the connection is closed; never
;;                              raises
;;   (imap-close! s)            closes the connection without LOGOUT
;;
;; Commands (each gets the next tag, a1, a2, ...):
;;   (imap-command s text ['literal data])
;;       sends "tag text"; with a literal, "tag text {n}", then (after the
;;       server's "+") the data (a bytevector, or a string sent as UTF-8).
;;       -> a result: the tagged status, its text and the untagged
;;       responses that came before it. NO and BAD are results, not errors.
;;   (imap-select s mailbox ['read-only #t])
;;       SELECT, or EXAMINE when read-only, of the mailbox (a name, quoted
;;       and in modified UTF-7 here) -> the result
;;   (imap-append s mailbox flags seconds message)
;;       APPEND to the mailbox: flags a list ("\\Seen"), seconds the internal
;;       date (#f for none), message a bytevector or byte string; its line
;;       ends are made CRLF -> the result
;;   (imap-idle s seconds ['until predicate])
;;       IDLE (RFC 2177) until an untagged response satisfies predicate
;;       (default: EXISTS or RECENT, new mail) or the seconds are up, then
;;       DONE. -> (values reason responses): reason until, timeout or
;;       refused (IDLE was answered NO or BAD: responses is then the result);
;;       responses the untagged responses that came. A BYE or a closed
;;       connection while idling raises.
;;   (imap-idle-start s) (imap-idle-wait s seconds) (imap-idle-done s)
;;       the same in steps, to watch several sessions from one loop: start
;;       -> #t (idling) or the result that refused it; wait -> the next
;;       untagged response as (response), '() when none came within seconds
;;       (the session stays usable); done sends DONE -> the untagged
;;       responses that came before IDLE's answer.
;;
;; Results and responses. A response is a list: its first line (without
;; CRLF), then for each literal in it a #(bytes) vector and the line that
;; goes on after it.
;;   (imap-ok? r) (imap-status r)   "OK", "NO" or "BAD"
;;   (imap-text r)                  the text after the status
;;   (imap-untagged r)              the untagged responses (lists)
;;   (imap-data r type)             the untagged data of one type, as
;;                                  Python's imaplib collects it: for
;;                                  "* 3 EXISTS" under "EXISTS" the "3", for
;;                                  "* SEARCH 4 5" under "SEARCH" the "4 5",
;;                                  for "* OK [UIDNEXT 9] ..." under "UIDNEXT"
;;                                  the "9"; a response with literals gives
;;                                  (text . literal) pairs and the text after
;;                                  the last one
;;   (imap-code text type)          the argument of a [TYPE arg] response
;;                                  code at the start of text ("" without
;;                                  one), or #f
;;
;; Mailbox names:
;;   (imap-utf7-encode name) (imap-utf7-decode text)
;;                                  modified UTF-7 (RFC 3501 5.1.3); a
;;                                  section that does not decode stays as it
;;                                  is
;;   (imap-mailbox name)            the name as a quoted string in modified
;;                                  UTF-7, ready for a command
;;   (imap-quote s)                 "s" with \ and " escaped
;;   (imap-astring s)               s as an atom when it can be one, else
;;                                  quoted
;;   (imap-internal-date seconds)   "16-Dec-2026 14:03:00 +0100" (local zone)
;;   (imap-list-entries r)          a LIST (or LSUB) result's mailboxes:
;;                                  ((name flags delimiter) ...), name decoded
;;                                  from modified UTF-7, flags as sent
;;                                  ("\\HasNoChildren" "\\Junk"), delimiter a
;;                                  string or #f (NIL)
;;   (imap-special-use entries flag)
;;                                  the name of the first entry with that
;;                                  flag (RFC 6154: "\\Junk", "\\Sent",
;;                                  "\\Archive", ...; any case), or #f
;;
;; Errors: (imap-error? e), (imap-error-kind e), (imap-error-message e).
;; Kinds: connect, tls, timeout, closed, io (from (creme socket)), bye (the
;; server said BYE and closed; message its text), protocol (an answer that
;; is not IMAP: no greeting, no "+" for a literal), auth and bad (LOGIN).
;;
;; Not covered: AUTHENTICATE (SASL), COMPRESS, pipelining several commands,
;; parsing FETCH, ENVELOPE or BODYSTRUCTURE into data (imap-data gives the
;; raw responses, the literals included).
;; ===========================================================================

(define-library (creme imap)
  (export imap-connect imap-session? imap-greeting imap-capabilities imap-login imap-logout imap-close!
          imap-command imap-select imap-append imap-idle imap-idle-start imap-idle-wait imap-idle-done
          imap-ok? imap-status imap-text imap-untagged imap-data imap-code
          imap-error? imap-error-kind imap-error-message
          imap-utf7-encode imap-utf7-decode imap-mailbox imap-quote imap-astring imap-internal-date
          imap-list-entries imap-special-use)
  (import (scheme base) (scheme char) (scheme cxr)
          (creme string) (creme regex) (creme extra) (creme time) (creme socket) (creme bytes))
  (begin
    ;; ------------------------------------------------------------------ errors

    (define-record-type <imap-error>
      (make-imap-error kind message)
      imap-error?
      (kind imap-error-kind)
      (message imap-error-message))

    (define (imap-raise kind message) (raise (make-imap-error kind message)))

    ;; Runs thunk with socket errors turned into imap errors of the same kind.
    (define (with-socket thunk)
      (guard (e ((socket-error? e) (imap-raise (socket-error-kind e) (error-object-message e))))
        (thunk)))

    (define (option opts key default)
      (cond ((or (null? opts) (null? (cdr opts))) default)
            ((eq? (car opts) key) (cadr opts))
            (else (option (cddr opts) key default))))

    ;; ------------------------------------------------------------------ bytes

    ;; Latin-1 both ways: one character per byte ((creme bytes), one native pass).
    (define (latin1-string bv) (bytes->string bv))
    (define (latin1-bytes s) (string->bytes s))

    ;; a bytevector as a byte string
    (define (bytes->text bv) (latin1-string bv))

    (define (text->bytes s)
      (if (bytevector? s) s (string->utf8 s)))

    ;; a byte string, or a bytevector, as bytes
    (define (byte-string->bytes s)
      (if (bytevector? s) s (latin1-bytes s)))

    ;; ------------------------------------------------------------------ the session

    (define-record-type <imap-session>
      (make-session socket timeout tags greeting caps bye idle ended)
      imap-session?
      (socket session-socket)
      (timeout session-timeout)
      (tags session-tags set-session-tags!)
      (greeting imap-greeting set-session-greeting!)
      (caps session-caps set-session-caps!)
      (bye session-bye set-session-bye!)
      (idle session-idle set-session-idle!)       ; the tag of a running IDLE
      (ended session-ended set-session-ended!))   ; the server ended it

    (define line-limit (* 256 1024 1024))
    (define literal-rx (regexp "\\{([0-9]+)\\}\\z"))
    (define eol-rx (regexp "\r?\n\\z"))

    ;; The next response: (line #(literal) line ...), or the eof object.
    (define (read-response s)
      (let ((sock (session-socket s)))
        (let loop ((parts '()))
          (let ((bv (with-socket (lambda () (socket-read-line sock 'limit line-limit)))))
            (if (eof-object? bv)
                (if (null? parts) bv (reverse parts))
                (let* ((line (regexp-replace eol-rx "" (bytes->text bv)))
                       (lit (regexp-search literal-rx line)))
                  (if lit
                      (let ((data (with-socket (lambda () (socket-read-bytes sock (string->number (cadr lit)))))))
                        (loop (cons (vector (if (eof-object? data) "" (bytes->text data))) (cons line parts))))
                      (reverse (cons line parts)))))))))

    (define (send s data)
      (with-socket (lambda () (socket-write (session-socket s) (text->bytes data)))))

    (define (next-tag! s)
      (set-session-tags! s (+ (session-tags s) 1))
      (string-append "a" (number->string (session-tags s))))

    (define (connection-ended s)
      (if (session-bye s)
          (imap-raise 'bye (session-bye s))
          (imap-raise 'closed "the server closed the connection")))

    (define bye-rx (regexp "^\\* BYE ?(.*)\\z"))
    (define tagged-rx (regexp "^(\\S+) ([A-Za-z]+) ?(.*)\\z"))

    ;; Notes what an untagged response says about the session.
    (define (note-untagged! s r)
      (let ((first (car r)))
        (cond ((regexp-search bye-rx first) => (lambda (m) (set-session-bye! s (cadr m))))
              ((caps-of-response r) => (lambda (caps) (set-session-caps! s caps))))))

    ;; Reads up to the tagged answer of tag -> #(status text untagged).
    (define (read-result s tag)
      (let loop ((untagged '()))
        (let ((r (read-response s)))
          (when (eof-object? r) (connection-ended s))
          (let ((first (car r)))
            (cond ((string-prefix? first "* ")
                   (note-untagged! s r)
                   (loop (cons r untagged)))
                  ((string-prefix? first (string-append tag " "))
                   (let ((m (regexp-search tagged-rx first)))
                     (vector (string-upcase (caddr m)) (cadddr m) (reverse untagged))))
                  (else (loop untagged)))))))

    ;; Waits for the server's "+" -> #t, or the tagged answer that came instead.
    (define (await-continuation s tag)
      (let loop ((untagged '()))
        (let ((r (read-response s)))
          (when (eof-object? r) (connection-ended s))
          (let ((first (car r)))
            (cond ((string-prefix? first "+") #t)
                  ((string-prefix? first "* ") (note-untagged! s r) (loop (cons r untagged)))
                  ((string-prefix? first (string-append tag " "))
                   (let ((m (regexp-search tagged-rx first)))
                     (vector (string-upcase (caddr m)) (cadddr m) (reverse untagged))))
                  (else (loop untagged)))))))

    (define (imap-command s text . opts)
      (let ((tag (next-tag! s))
            (literal (option opts 'literal #f)))
        (if literal
            (let ((data (text->bytes literal)))
              (send s (string-append tag " " text " {" (number->string (bytevector-length data)) "}\r\n"))
              (let ((go (await-continuation s tag)))
                (if (vector? go)
                    go
                    (begin
                      (send s (bytevector-append data (string->utf8 "\r\n")))
                      (read-result s tag)))))
            (begin
              (send s (string-append tag " " text "\r\n"))
              (read-result s tag)))))

    (define (imap-ok? r) (string=? (vector-ref r 0) "OK"))
    (define (imap-status r) (vector-ref r 0))
    (define (imap-text r) (vector-ref r 1))
    (define (imap-untagged r) (vector-ref r 2))

    ;; ------------------------------------------------------------------ data

    (define untagged-num-rx (regexp "^\\* ([0-9]+) ([A-Za-z-]+)(?: (.*))?\\z"))
    (define untagged-rx (regexp "^\\* ([A-Za-z-]+)(?: (.*))?\\z"))
    (define code-rx (regexp "^\\[([A-Za-z-]+)(?: ([^\\]]*))?\\]"))

    (define (response-items first rest)
      (let loop ((text first) (rest rest) (out '()))
        (if (and (pair? rest) (vector? (car rest)))
            (loop (if (pair? (cdr rest)) (cadr rest) "") (if (pair? (cdr rest)) (cddr rest) '())
                  (cons (cons text (vector-ref (car rest) 0)) out))
            (reverse (cons text out)))))

    ;; The data of one untagged response under type, '() for another type.
    (define (response-data resp type)
      (let* ((first (car resp))
             (num (regexp-search untagged-num-rx first))
             (plain (and (not num) (regexp-search untagged-rx first))))
        (cond
          ((and num (string-ci=? (caddr num) type))
           (response-items (string-append (cadr num) (if (cadddr num) (string-append " " (cadddr num)) "")) (cdr resp)))
          ((and plain (string-ci=? (cadr plain) type))
           (response-items (or (caddr plain) "") (cdr resp)))
          ((and plain (member (string-upcase (cadr plain)) '("OK" "NO" "BAD" "BYE" "PREAUTH")) (caddr plain))
           (let ((c (regexp-search code-rx (caddr plain))))
             (if (and c (string-ci=? (cadr c) type)) (list (or (caddr c) "")) '())))
          (else '()))))

    (define (imap-data r type)
      (append-map (lambda (resp) (response-data resp type)) (imap-untagged r)))

    (define (imap-code text type)
      (let ((c (regexp-search code-rx text)))
        (and c (string-ci=? (cadr c) type) (or (caddr c) ""))))

    ;; ------------------------------------------------------------------ capabilities

    (define (words s) (filter (lambda (w) (not (string=? w ""))) (regexp-split (regexp "\\s+") s)))

    (define (caps-of-text text)
      (let ((c (imap-code text "CAPABILITY")))
        (and c (map string-upcase (words c)))))

    ;; The capabilities a response names (a CAPABILITY response, or a code), or #f.
    (define (caps-of-response r)
      (let* ((first (car r))
             (plain (regexp-search untagged-rx first)))
        (and plain
             (cond ((string-ci=? (cadr plain) "CAPABILITY") (map string-upcase (words (or (caddr plain) ""))))
                   ((member (string-upcase (cadr plain)) '("OK" "PREAUTH")) (and (caddr plain) (caps-of-text (caddr plain))))
                   (else #f)))))

    (define (imap-capabilities s)
      (or (session-caps s)
          (let ((r (imap-command s "CAPABILITY")))
            (or (session-caps s)
                (begin (set-session-caps! s '()) '())))))

    ;; ------------------------------------------------------------------ connecting

    (define (imap-connect host port . opts)
      (let* ((starttls (option opts 'starttls #f))
             (tls (and (option opts 'tls #t) (not starttls)))
             (timeout (option opts 'timeout 30))
             (ca-file (option opts 'ca-file #f))
             (sock (with-socket (lambda () (socket-connect host port 'tls tls 'timeout timeout 'ca-file ca-file))))
             (s (make-session sock timeout 0 #f #f #f #f #f)))
        (guard (e (#t (socket-close! sock) (raise e)))
          (let ((greeting (read-response s)))
            (when (eof-object? greeting) (imap-raise 'protocol "no greeting"))
            (let ((first (car greeting)))
              (cond ((regexp-search bye-rx first) => (lambda (m) (imap-raise 'bye (cadr m))))
                    ((not (or (string-prefix? first "* OK") (string-prefix? first "* PREAUTH")))
                     (imap-raise 'protocol (string-append "invalid greeting: " first))))
              (set-session-greeting! s first)
              (note-untagged! s greeting)))
          (when starttls
            (let ((r (imap-command s "STARTTLS")))
              (unless (imap-ok? r) (imap-raise 'tls (string-append "STARTTLS refused: " (imap-text r))))
              (with-socket (lambda () (socket-start-tls! sock 'ca-file ca-file)))
              (set-session-caps! s #f)))
          s)))

    (define needs-literal-rx (regexp "[\r\n\\x80-\\x{10FFFF}]"))

    (define (imap-login s user password)
      (let* ((args (string-append "LOGIN " (imap-astring user)))
             (r (if (regexp-search needs-literal-rx password)
                    (imap-command s args 'literal password)
                    (imap-command s (string-append args " " (imap-quote password))))))
        (cond ((imap-ok? r)
               (set-session-caps! s (or (caps-of-text (imap-text r))
                                        (let ((d (imap-data r "CAPABILITY")))
                                          (and (pair? d) (string? (car (last-pair d))) (map string-upcase (words (car (last-pair d))))))))
               r)
              ((string=? (imap-status r) "BAD") (imap-raise 'bad (imap-text r)))
              (else (imap-raise 'auth (imap-text r))))))

    (define (imap-logout s)
      (guard (e (#t #f))
        (let ((tag (next-tag! s)))
          (send s (string-append tag " LOGOUT\r\n"))
          (read-result s tag)))
      (imap-close! s))

    (define (imap-close! s)
      (guard (e (#t #f)) (socket-close! (session-socket s))))

    ;; ------------------------------------------------------------------ commands

    (define (imap-select s mailbox . opts)
      (imap-command s (string-append (if (option opts 'read-only #f) "EXAMINE " "SELECT ") (imap-mailbox mailbox))))

    (define month-abbrevs '#("Jan" "Feb" "Mar" "Apr" "May" "Jun" "Jul" "Aug" "Sep" "Oct" "Nov" "Dec"))

    (define (imap-internal-date seconds)
      (let ((t (time->string seconds "%d-%m-%Y %H:%M:%S %z" "local")))
        (string-append (substring t 0 3)
                       (vector-ref month-abbrevs (- (string->number (substring t 3 5)) 1))
                       (substring t 5 (string-length t)))))

    ;; bare CR or LF -> CR LF
    (define (crlf-bytes bv)
      (let ((out (open-output-bytevector)) (n (bytevector-length bv)))
        (let loop ((i 0))
          (when (< i n)
            (let ((b (bytevector-u8-ref bv i)))
              (cond ((= b 13)
                     (write-u8 13 out) (write-u8 10 out)
                     (loop (if (and (< (+ i 1) n) (= (bytevector-u8-ref bv (+ i 1)) 10)) (+ i 2) (+ i 1))))
                    ((= b 10) (write-u8 13 out) (write-u8 10 out) (loop (+ i 1)))
                    (else (write-u8 b out) (loop (+ i 1)))))))
        (get-output-bytevector out)))

    (define (imap-append s mailbox flags seconds message)
      (imap-command s (string-append "APPEND " (imap-mailbox mailbox)
                                     (if (null? flags) "" (string-append " (" (string-join flags " ") ")"))
                                     (if seconds (string-append " \"" (imap-internal-date seconds) "\"") ""))
                    'literal (crlf-bytes (byte-string->bytes message))))

    (define new-mail-rx (regexp "^\\* [0-9]+ (?i:EXISTS|RECENT)"))
    (define (new-mail? r) (regexp-search new-mail-rx (car r)))

    ;; IDLE in three steps, for a caller that watches several connections.
    (define (imap-idle-start s)
      (let ((tag (next-tag! s)))
        (send s (string-append tag " IDLE\r\n"))
        (let ((go (await-continuation s tag)))
          (if (vector? go)
              go
              (begin (set-session-idle! s tag) #t)))))

    ;; The next untagged response within seconds -> (response), or '() when none came (or the server ended the IDLE
    ;; itself: then imap-idle-done does not wait for an answer).
    (define (imap-idle-wait s seconds)
      (let ((sock (session-socket s))
            (tag (or (session-idle s) (imap-raise 'protocol "not idling"))))
        (let ((r (guard (e ((and (imap-error? e) (eq? (imap-error-kind e) 'timeout)) #f))
                   (with-socket (lambda () (socket-set-timeout! sock (max seconds 0.01))))
                   (read-response s))))
          (with-socket (lambda () (socket-set-timeout! sock (session-timeout s))))
          (cond ((not r) '())
                ((eof-object? r) (set-session-idle! s #f) (connection-ended s))
                ((regexp-search bye-rx (car r))
                 (note-untagged! s r)
                 (set-session-idle! s #f)
                 (imap-close! s)
                 (connection-ended s))
                ((string-prefix? (car r) "* ") (note-untagged! s r) (list r))
                ((string-prefix? (car r) (string-append tag " ")) (set-session-ended! s #t) '())
                (else '())))))

    ;; DONE, and the end of the IDLE -> the untagged responses that came before its answer
    (define (imap-idle-done s)
      (let ((tag (session-idle s)))
        (set-session-idle! s #f)
        (cond ((not tag) '())
              ((session-ended s) (set-session-ended! s #f) '())
              (else
               (send s "DONE\r\n")
               (imap-untagged (read-result s tag))))))

    (define (imap-idle s seconds . opts)
      (let ((until (option opts 'until new-mail?))
            (go (imap-idle-start s)))
        (if (vector? go)
            (values 'refused go)
            (let ((deadline (+ (current-time) seconds)))
              (let loop ((got '()))
                (let ((left (- deadline (current-time))))
                  (if (<= left 0)
                      (values 'timeout (append (reverse got) (imap-idle-done s)))
                      (let ((rs (imap-idle-wait s left)))
                        (cond ((session-ended s) (imap-idle-done s) (values 'timeout (reverse got)))
                              ((null? rs) (loop got))
                              ((until (car rs)) (values 'until (append (reverse (cons (car rs) got)) (imap-idle-done s))))
                              (else (loop (cons (car rs) got))))))))))))

    ;; ------------------------------------------------------------------ mailbox names

    ;; UTF-16 code units of a string
    (define (utf16-units s)
      (append-map (lambda (c)
                    (let ((n (char->integer c)))
                      (if (> n #xFFFF)
                          (let ((v (- n #x10000))) (list (+ #xD800 (quotient v 1024)) (+ #xDC00 (remainder v 1024))))
                          (list n))))
                  (string->list s)))

    (define b64-alphabet "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+,")

    ;; modified base64 of the UTF-16BE bytes of units, without padding
    (define (b64-units units)
      (let* ((bytes (append-map (lambda (u) (list (quotient u 256) (remainder u 256))) units))
             (out (open-output-string)))
        (let loop ((bs bytes))
          (unless (null? bs)
            (let* ((b0 (car bs))
                   (b1 (and (pair? (cdr bs)) (cadr bs)))
                   (b2 (and b1 (pair? (cddr bs)) (caddr bs)))
                   (n (+ (* b0 65536) (* (or b1 0) 256) (or b2 0))))
              (write-char (string-ref b64-alphabet (quotient n 262144)) out)
              (write-char (string-ref b64-alphabet (remainder (quotient n 4096) 64)) out)
              (when b1 (write-char (string-ref b64-alphabet (remainder (quotient n 64) 64)) out))
              (when b2 (write-char (string-ref b64-alphabet (remainder n 64)) out))
              (loop (if b2 (cdddr bs) '())))))
        (get-output-string out)))

    (define (imap-utf7-encode s)
      (let ((out (open-output-string)))
        (let loop ((cs (string->list s)) (buf '()))
          (define (flush!)
            (unless (null? buf)
              (write-string (string-append "&" (b64-units (utf16-units (list->string (reverse buf)))) "-") out)))
          (cond ((null? cs) (flush!) (get-output-string out))
                ((<= #x20 (char->integer (car cs)) #x7e)
                 (flush!)
                 (write-string (if (char=? (car cs) #\&) "&-" (string (car cs))) out)
                 (loop (cdr cs) '()))
                (else (loop (cdr cs) (cons (car cs) buf)))))))

    (define (b64-value c)
      (let loop ((i 0))
        (cond ((= i 64) #f)
              ((char=? (string-ref b64-alphabet i) c) i)
              (else (loop (+ i 1))))))

    ;; the text of a modified base64 section, or #f when it is not valid UTF-16BE
    (define (decode-section g)
      (let ((digits (map b64-value (string->list g))))
        (and (every (lambda (v) v) digits)
             (let loop ((vs digits) (acc 0) (bits 0) (bytes '()))
               (if (null? vs)
                   (let ((bytes (reverse bytes)))
                     (and (even? (length bytes))
                          (let units ((bs bytes) (out '()))
                            (if (null? bs)
                                (let chars ((us (reverse out)) (cs '()))
                                  (cond ((null? us) (list->string (reverse cs)))
                                        ((<= #xD800 (car us) #xDBFF)
                                         (and (pair? (cdr us)) (<= #xDC00 (cadr us) #xDFFF)
                                              (chars (cddr us)
                                                     (cons (integer->char (+ #x10000 (* 1024 (- (car us) #xD800)) (- (cadr us) #xDC00))) cs))))
                                        ((<= #xDC00 (car us) #xDFFF) #f)
                                        (else (chars (cdr us) (cons (integer->char (car us)) cs)))))
                                (units (cddr bs) (cons (+ (* 256 (car bs)) (cadr bs)) out))))))
                   (let ((acc (+ (* acc 64) (car vs))) (bits (+ bits 6)))
                     (if (>= bits 8)
                         (loop (cdr vs) (remainder acc (expt 2 (- bits 8))) (- bits 8)
                               (cons (quotient acc (expt 2 (- bits 8))) bytes))
                         (loop (cdr vs) acc bits bytes))))))))

    (define utf7-section-rx (regexp "&([^-]*)-"))

    (define (imap-utf7-decode s)
      (if (not (string-contains? s "&"))
          s
          (let ((out (open-output-string)))
            (let loop ((start 0))
              (let ((m (regexp-match-positions utf7-section-rx s start)))
                (if (not m)
                    (begin (write-string (substring s start (string-length s)) out)
                           (get-output-string out))
                    (let* ((g (substring s (car (cadr m)) (cdr (cadr m))))
                           (text (if (string=? g "") "&" (decode-section g))))
                      (write-string (substring s start (caar m)) out)
                      (write-string (or text (substring s (caar m) (cdar m))) out)
                      (loop (cdar m)))))))))

    (define (imap-quote s)
      (string-append "\"" (string-replace (string-replace s "\\" "\\\\") "\"" "\\\"") "\""))

    (define non-atom-rx (regexp "[(){ \\x00-\\x1f\\x7f%*\\\\\"\\]\\x80-\\x{10FFFF}]"))

    (define (imap-astring s)
      (if (or (string=? s "") (regexp-search non-atom-rx s)) (imap-quote s) s))

    (define (imap-mailbox name) (imap-quote (imap-utf7-encode name)))

    ;; ------------------------------------------------------------------ LIST

    (define list-rx (regexp "^\\(([^)]*)\\) (NIL|\"(?:[^\"\\\\]|\\\\.)*\"|[^ ]+) ?(.*)\\z"))

    (define (unquote-string s)
      (if (and (>= (string-length s) 2) (string-prefix? s "\"") (string-suffix? s "\""))
          (regexp-replace-all (regexp "\\\\(.)") "\\1" (substring s 1 (- (string-length s) 1)))
          s))

    (define (utf8-text s)
      (let ((decoded (guard (e (#t #f)) (utf8->string (latin1-bytes s)))))
        (or decoded s)))

    (define (list-entry resp)
      (let* ((items (response-data resp "LIST"))
             (items (if (null? items) (response-data resp "LSUB") items)))
        (and (pair? items)
             (let* ((item (car items))
                    (text (if (pair? item) (car item) item))
                    (m (regexp-search list-rx text)))
               (and m
                    (let ((name (if (pair? item)
                                    (cdr item)
                                    (unquote-string (string-trim (cadddr m)))))
                          (delimiter (caddr m)))
                      (list (imap-utf7-decode (utf8-text name))
                            (words (cadr m))
                            (if (string-ci=? delimiter "NIL") #f (unquote-string delimiter)))))))))

    (define (imap-list-entries r)
      (filter-map list-entry (imap-untagged r)))

    (define (imap-special-use entries flag)
      (let ((hits (filter (lambda (e) (any (lambda (f) (string-ci=? f flag)) (cadr e))) entries)))
        (and (pair? hits) (car (car hits)))))))
