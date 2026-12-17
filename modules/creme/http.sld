;; (creme http): HTTP(S) clients.
;;
;; The native ones (Crystal's HTTP::Client, 30 s timeouts), giving (("status" . 200) ("headers" ("name" . "value")
;; ...) ("body" . "text")), the keys strings (read them with assoc):
;;   (http-get url [headers]) (http-head url [headers]) (http-delete url [headers])
;;   (http-post url body [headers]) (http-put url body [headers]) (http-patch url body [headers])
;;   (http-request method url [headers [body]])
;;
;; One exchange over (creme socket), for a program that must know how far a request got (did it go out?) and wants
;; one timeout for each step: one connection per request (Connection: close), a redirect returned as it is (never
;; followed), the body as bytes:
;;   (http-exchange method url headers body timeout on-headers)
;;       -> (values status headers body): headers an alist of (lowercased-name . value) in the order they came, body
;;          a bytevector. `headers` are (name . value) pairs sent after Accept-Encoding: identity, Content-Length and
;;          Host; `body` a string (sent as UTF-8) or #f; `timeout` seconds for connecting and for each read and write.
;;          (on-headers status headers) is called before the body is read. An answer that is no success (not 2xx)
;;          whose body cannot be read has an empty one.
;;   (http-header headers name)   the first value of a header (name lowercased), or #f.
;; A failure raises an error object: (http-failure? e), (http-failure-kind e) one of
;;   unreachable  no connection, or it broke while the request was being written: it did not get through
;;   timeout      connecting, writing or reading took longer than `timeout`
;;   broke        the connection broke while the answer was read, or the answer was no HTTP: the request may have
;;                been acted on
;; and error-object-message the reason (the texts Python's http.client and urllib give, where it is ours to say).
(define-library (creme http)
  (import (creme builtin http) (scheme base) (scheme char) (creme socket) (creme string) (creme regex))
  (export http-delete http-get http-head http-patch http-post http-put
          http-request
          http-exchange http-header http-failure? http-failure-kind)
  (begin
    (define (fail kind text) (error text 'http-failure kind))

    (define (http-failure? e)
      (and (error-object? e)
           (let ((irritants (error-object-irritants e)))
             (and (pair? irritants) (eq? (car irritants) 'http-failure) (pair? (cdr irritants))))))

    (define (http-failure-kind e) (and (http-failure? e) (cadr (error-object-irritants e))))

    (define (http-header headers name)
      (let ((hit (assoc name headers))) (and hit (cdr hit))))

    ;; ------------------------------------------------------------------ the URL

    ;; scheme, netloc (as written: the Host header), host to connect to, port, and the target (path and query).
    (define url-rx (regexp "^([A-Za-z][A-Za-z0-9+.-]*)://([^/?#]*)([^#]*)"))

    (define (split-url url)
      (let ((m (regexp-search url-rx url)))
        (unless m (fail 'broke (string-append "unknown url type: " (py-quote url))))
        (let* ((scheme (string-downcase (list-ref m 1)))
               (netloc (list-ref m 2))
               (target (let ((t (list-ref m 3))) (if (string=? t "") "/" t)))
               (hostport (let ((at (last-index netloc #\@)))
                           (if at (substring netloc (+ at 1) (string-length netloc)) netloc))))
          (unless (member scheme '("http" "https"))
            (fail 'unreachable (string-append "<urlopen error unknown url type: " scheme ">")))
          (when (string=? hostport "") (fail 'unreachable "no host given"))
          (let-values (((host port) (host-and-port hostport (if (string=? scheme "https") 443 80))))
            (values scheme netloc host port target)))))

    ;; http.client's _get_hostport: an IPv6 literal in brackets, a port after the last colon.
    (define (host-and-port hostport default)
      (let* ((colon (last-index hostport #\:))
             (bracket (last-index hostport #\])))
        (if (and colon (or (not bracket) (> colon bracket)))
            (let ((port (substring hostport (+ colon 1) (string-length hostport)))
                  (host (substring hostport 0 colon)))
              (cond ((string=? port "") (values (unbracket host) default))
                    ((regexp-matches? (regexp "^[0-9]+$") port) (values (unbracket host) (string->number port)))
                    (else (fail 'broke (string-append "nonnumeric port: " (py-quote port))))))
            (values (unbracket hostport) default))))

    (define (unbracket host)
      (if (and (> (string-length host) 1) (char=? (string-ref host 0) #\[)
               (char=? (string-ref host (- (string-length host) 1)) #\]))
          (substring host 1 (- (string-length host) 1))
          host))

    (define (last-index s ch)
      (let loop ((i (- (string-length s) 1)))
        (cond ((< i 0) #f) ((char=? (string-ref s i) ch) i) (else (loop (- i 1))))))

    (define (py-quote s) (string-append "'" s "'"))

    ;; ------------------------------------------------------------------ the exchange

    (define (http-exchange method url headers body timeout on-headers)
      (let-values (((scheme netloc host port target) (split-url url)))
        (let* ((payload (and body (string->utf8 body)))
               (request (request-bytes method target netloc headers payload))
               (conn (guard (e ((socket-error? e)
                                (if (eq? (socket-error-kind e) 'timeout)
                                    (fail 'timeout "timed out")
                                    (fail 'unreachable (reason e)))))
                       (socket-connect host port 'tls (string=? scheme "https") 'timeout timeout))))
          (dynamic-wind
            (lambda () #f)
            (lambda ()
              (guard (e ((socket-error? e)
                         (if (eq? (socket-error-kind e) 'timeout)
                             (fail 'timeout "timed out")
                             (fail 'unreachable (reason e)))))
                (socket-write conn request))
              (guard (e ((socket-error? e)
                         (if (eq? (socket-error-kind e) 'timeout)
                             (fail 'timeout "timed out")
                             (fail 'broke (reason e)))))
                (read-response conn method on-headers)))
            (lambda () (socket-close! conn))))))

    ;; The system's text of a socket error, without (creme socket)'s prefix and Crystal's "Error ...: ".
    (define (reason e)
      (let* ((text (error-object-message e))
             (m (regexp-search (regexp "^socket [a-z]+: (?:.*: )?([^:]+)$") text)))
        (if m (list-ref m 1) text)))

    ;; urllib's request: Accept-Encoding first (http.client), Content-Length and Host (unredirected), the request's
    ;; own headers, Connection: close.
    (define (request-bytes method target netloc headers payload)
      (let ((p (open-output-bytevector)))
        (define (line . parts)
          (for-each (lambda (s) (write-bytevector (string->utf8 s) p)) parts)
          (write-bytevector (bytevector 13 10) p))
        (line method " " target " HTTP/1.1")
        (line "Accept-Encoding: identity")
        (when payload (line "Content-Length: " (number->string (bytevector-length payload))))
        (line "Host: " netloc)
        (for-each (lambda (h) (line (car h) ": " (cdr h))) headers)
        (line "Connection: close")
        (line)
        (when payload (write-bytevector payload p))
        (get-output-bytevector p)))

    ;; ------------------------------------------------------------------ the answer

    ;; bytes.decode("iso-8859-1"); an ASCII line (as good as all are) is its UTF-8 reading, made at once
    (define (latin1 bv)
      (let ((ascii (guard (e (#t #f)) (utf8->string bv))))
        (if (and ascii (= (string-length ascii) (bytevector-length bv)))
            ascii
            (latin1-bytes bv))))

    (define (latin1-bytes bv)
      (let ((p (open-output-string)))
        (let loop ((i 0))
          (when (< i (bytevector-length bv))
            (write-char (integer->char (bytevector-u8-ref bv i)) p)
            (loop (+ i 1))))
        (get-output-string p)))

    (define (chomp s)
      (let loop ((n (string-length s)))
        (if (and (> n 0) (memv (string-ref s (- n 1)) '(#\return #\newline)))
            (loop (- n 1))
            (substring s 0 n))))

    (define max-line 65536)

    ;; readline(65537): a line with its end, the last one without it, or the eof; longer is LineTooLong.
    (define (read-line* conn what)
      (let ((bv (socket-read-line conn 'limit (+ max-line 1))))
        (cond ((eof-object? bv) "")
              ((> (bytevector-length bv) max-line)
               (fail 'broke (string-append "got more than 65536 bytes when reading " what)))
              (else (latin1 bv)))))

    ;; str.split()'s whitespace, in a line read as latin-1
    (define (py-space? c) (memv (char->integer c) '(9 10 11 12 13 28 29 30 31 32 133 160)))

    (define (split-words s limit)
      (let loop ((i 0) (words '()))
        (let skip ((i i))
          (cond ((= i (string-length s)) (reverse words))
                ((py-space? (string-ref s i)) (skip (+ i 1)))
                ((= (length words) limit) (reverse (cons (substring s i (string-length s)) words)))
                (else (let word ((j i))
                        (if (or (= j (string-length s)) (py-space? (string-ref s j)))
                            (loop j (cons (substring s i j) words))
                            (word (+ j 1)))))))))

    ;; http.client's _read_status: (version . status); the line itself is the BadStatusLine.
    (define (read-status conn)
      (let ((line (read-line* conn "status line")))
        (when (string=? line "") (fail 'broke "Remote end closed connection without response"))
        (let* ((words (split-words line 2))
               (version (if (>= (length words) 2) (car words) ""))
               (code (and (>= (length words) 2) (cadr words)))
               (status (and code (regexp-matches? (regexp "^[+-]?[0-9]+(?:_[0-9]+)*$") code)
                            (string->number (string-replace (string-replace code "_" "") "+" "")))))
          (unless (string-prefix? version "HTTP/") (fail 'broke line))
          (unless (and status (<= 100 status 999)) (fail 'broke line))
          (cons version status))))

    ;; http.client's begin(): the status line (100 Continue skipped), the headers, the body by its framing.
    (define (read-response conn method on-headers)
      (let loop ()
        (let* ((vs (read-status conn)) (version (car vs)) (status (cdr vs)))
          (if (= status 100)
              (begin (read-headers conn) (loop))
              (begin
                (unless (or (member version '("HTTP/1.0" "HTTP/0.9")) (string-prefix? version "HTTP/1."))
                  (fail 'broke version))
                (let ((headers (read-headers conn)))
                  (on-headers status headers)
                  (values status headers
                          (if (and (>= status 200) (< status 300))
                              (read-body conn method status headers)
                              (guard (e (#t (bytevector))) (read-body conn method status headers))))))))))

    (define (read-headers conn)
      (let loop ((out '()) (count 0))
        (let ((line (read-line* conn "header line")))
          (cond ((member line '("\r\n" "\n" "")) (reverse out))
                ((>= count 100) (fail 'broke "got more than 100 headers"))
                ((and (pair? out) (memv (string-ref line 0) '(#\space #\tab)))
                 (loop (cons (cons (caar out) (string-append (cdar out) " " (string-trim (chomp line)))) (cdr out))
                       (+ count 1)))
                (else
                 (let ((colon (string-index-of line ":")))
                   (loop (if colon
                             (cons (cons (string-downcase (substring line 0 colon))
                                         (string-trim (chomp (substring line (+ colon 1) (string-length line)))))
                                   out)
                             out)
                         (+ count 1))))))))

    (define (read-body conn method status headers)
      (let ((encoding (http-header headers "transfer-encoding"))
            (length (let ((v (http-header headers "content-length")))
                      (and v (regexp-matches? (regexp "^[+]?[0-9]+$") v) (string->number (string-replace v "+" ""))))))
        (cond ((string=? method "HEAD") (bytevector))
              ((and encoding (string=? (string-downcase encoding) "chunked")) (read-chunked conn))
              ((or (memv status '(204 304)) (< status 200)) (bytevector))
              (length (read-exactly conn length))
              (else (read-to-end conn)))))

    (define (read-exactly conn n)
      (if (= n 0)
          (bytevector)
          (let ((bv (socket-read-bytes conn n)))
            (let ((got (if (eof-object? bv) 0 (bytevector-length bv))))
              (if (< got n)
                  (fail 'broke (string-append "IncompleteRead(" (number->string got) " bytes read, "
                                              (number->string (- n got)) " more expected)"))
                  bv)))))

    (define (read-to-end conn)
      (let ((p (open-output-bytevector)))
        (let loop ()
          (let ((bv (socket-read-bytes conn 65536)))
            (unless (eof-object? bv)
              (write-bytevector bv p)
              (when (= (bytevector-length bv) 65536) (loop)))))
        (get-output-bytevector p)))

    ;; _readall_chunked: a chunk size that is no number, or a chunk cut short, is IncompleteRead of the chunks read.
    (define (read-chunked conn)
      (let ((p (open-output-bytevector)))
        (define (incomplete)
          (fail 'broke (string-append "IncompleteRead("
                                      (number->string (bytevector-length (get-output-bytevector p))) " bytes read)")))
        (let loop ((first? #t))
          (unless first?
            (let ((crlf (socket-read-bytes conn 2)))
              (when (or (eof-object? crlf) (< (bytevector-length crlf) 2)) (incomplete))))
          (let* ((line (read-line* conn "chunk size"))
                 (size-text (let ((semi (string-index-of line ";")))
                              (string-trim (if semi (substring line 0 semi) line))))
                 (size (and (regexp-matches? (regexp "^[+]?(?:0[xX])?[0-9A-Fa-f]+(?:_[0-9A-Fa-f]+)*$") size-text)
                            (string->number (regexp-replace-all (regexp "^[+]?(?:0[xX])?|_") "" size-text) 16))))
            (unless size (incomplete))
            (if (= size 0)
                (let trailers ()
                  (let ((t (read-line* conn "trailer line")))
                    (unless (member t '("\r\n" "\n" "")) (trailers))))
                (let ((bv (socket-read-bytes conn size)))
                  (when (or (eof-object? bv) (< (bytevector-length bv) size)) (incomplete))
                  (write-bytevector bv p)
                  (loop #f)))))
        (get-output-bytevector p)))))
