;; ===========================================================================
;; (creme mime): mail messages, read and written. Python's email package
;; under policy.default is the definition: a message read here gives the
;; parts, parameters, payloads and header texts that
;; email.message_from_bytes(raw, policy=policy.default) gives, and one
;; written here has the headers and lines EmailMessage.as_bytes() writes.
;;
;; Bytes and text. A raw message is handled as a "byte string": one
;; character per byte (Latin-1), so that string indexes are byte offsets
;; and (creme regex) works on it.
;;   (bytes->latin1 bv [start end])  a bytevector as a byte string
;;   (latin1->bytes s)               and back
;;   (utf8-decode bv [start end])    UTF-8 text, U+FFFD for each invalid
;;                                   sequence (as Python's "replace")
;;   (charset-decode bv charset)     text in that charset, invalid bytes
;;                                   replaced: utf-8, us-ascii, latin-1,
;;                                   windows-1252 and iso-8859-15 under
;;                                   their usual names and aliases here,
;;                                   any other charset through iconv(1)
;;                                   (invalid bytes dropped); an unknown
;;                                   charset raises a mime error of kind
;;                                   unknown-charset
;;   (mime-error? e) (mime-error-kind e) (mime-error-message e)
;;                                   the condition this library raises;
;;                                   the kind is a symbol
;;
;; Transfer encodings:
;;   (base64-encode-bytes bv)        base64 without line breaks
;;   (base64-decode-lenient s)       base64 as an encoded word is decoded:
;;                                   strict with the padding repaired, else
;;                                   every 4 valid characters, else the text
;;                                   itself (bpo-27397) -> bytevector
;;   (base64-decoded-length s)       the length of that, without decoding
;;                                   clean data
;;   (qp-decode s)                   quoted-printable -> bytevector
;;   (qp-encode-body s maxlen)       a body as quoted-printable, lines at
;;                                   most maxlen long, "\n" line ends
;;
;; Reading a message:
;;   (parse-message s ['default-type t])
;;                                   a byte string -> a part: its headers,
;;                                   then a body (byte string) or sub-parts.
;;                                   Multipart bodies are split at their
;;                                   boundary lines (the line break before a
;;                                   boundary belongs to it; a missing close
;;                                   boundary ends the last part at the
;;                                   end); message/rfc822 holds one parsed
;;                                   message
;;   (part? x)
;;   (part-headers p)                ((name . value) ...): value a byte
;;                                   string, the line breaks of folding
;;                                   removed
;;   (part-header p name)            the first value of that header (any
;;                                   case), or #f
;;   (part-children p)               sub-parts, '() for a leaf
;;   (part-multipart? p)
;;   (walk-parts p)                  this part, then its sub-parts, depth
;;                                   first
;;   (part-content-type p)           "text/plain" ..., the default for a
;;                                   missing or broken Content-Type
;;   (part-param p name [header])    a parameter of Content-Type (or that
;;                                   header), unquoted, RFC 2231 continued
;;                                   and decoded; #f if missing
;;   (part-content-disposition p)    "inline", "attachment" or #f
;;   (part-filename p)               the filename (or Content-Type name), #f
;;   (part-payload p)                the body with its transfer encoding
;;                                   undone -> bytevector (#f for a
;;                                   multipart)
;;   (part-payload-length p)         its length, without decoding clean
;;                                   base64
;;   (part-text p)                   a text part's payload decoded with its
;;                                   charset (default us-ascii), errors
;;                                   replaced
;;   (part-charset p)                the charset parameter, lower case, or #f
;;   (header-display name value)     a header value as text: encoded words
;;                                   (RFC 2047) decoded, raw 8-bit text read
;;                                   as UTF-8, addresses written as
;;                                   `Name <addr>` (quoted when the name has
;;                                   specials), dates written again from the
;;                                   parsed date (Python's str(msg[name]))
;;   (decode-header-words value)     an unstructured header value with its
;;                                   encoded words decoded
;;
;; Writing a message:
;;   (address-header-folded name addresses)
;;                                   "Name: \"A\" <a@x>, b@y\n" folded to 78
;;                                   columns; addresses are ("display name"
;;                                   . "addr") pairs, "" for no name; a
;;                                   non-ASCII name becomes an encoded word
;;   (unstructured-header-folded name value)
;;                                   a header with an unstructured value
;;                                   (Subject), folded; words that do not fit
;;                                   and non-ASCII words become encoded words
;;   (msgid-header-folded name ids)  In-Reply-To or References: a list of
;;                                   "<id@host>" strings, folded
;;   (decode-header-text value)      the text a header value written by the
;;                                   folders above stands for (the value
;;                                   with surrogate escapes resolved)
;;   (address-display addresses)     the addresses as `Name <a@x>, b@y`
;;   (text-part-encode text)         -> (values cte payload): the transfer
;;                                   encoding a UTF-8 text part gets (7bit,
;;                                   8bit, quoted-printable or base64,
;;                                   whichever is shortest, as set_content
;;                                   chooses) and the payload in it
;;   (make-boundary)                 "===============" + 19 random digits
;;                                   + "=="
;;   (alternative-message headers plain html)
;;                                   headers (folded lines, as the folders
;;                                   above return them) + MIME-Version and
;;                                   a multipart/alternative of the two text
;;                                   parts, "\n" line ends -> a string; make
;;                                   it CRLF for SMTP
;;   (alternative-message headers ((subtype . text) ...))
;;                                   the same with any number of UTF-8 text
;;                                   parts, plainest first: ("plain" . text),
;;                                   ("html" . html), or any text/ subtype
;;                                   ("vnd.google.email-reaction+json" ...)
;;   (mail-date [seconds])           "Wed, 16 Dec 2026 14:03:00 +0100": the
;;                                   time in the local zone
;;   (parsedate-tz text)             email.utils' _parsedate_tz: a Date
;;                                   header -> (year month day hour minute
;;                                   second offset), offset in seconds or #f
;;                                   (-0000, no zone); #f when it is no date
;;   (make-message-id domain)        "<time.pid.random@domain>" (the pid
;;                                   part random)
;;
;; Not covered: writing attachments, reading S/MIME, other policies
;; (compat32's header folding), charsets of headers beyond what iconv(1)
;; knows.
;; ===========================================================================

(define-library (creme mime)
  (export bytes->latin1 latin1->bytes utf8-decode charset-decode
          mime-error? mime-error-kind mime-error-message
          base64-encode-bytes base64-decode-lenient base64-decoded-length qp-decode qp-encode-body
          parse-message part? part-headers part-header part-children part-multipart? walk-parts
          part-content-type part-param part-content-disposition part-filename part-payload part-payload-length
          part-text part-charset
          header-display decode-header-words
          address-header-folded unstructured-header-folded msgid-header-folded decode-header-text address-display
          text-part-encode make-boundary alternative-message mail-date make-message-id
          parsedate-tz)
  (import (scheme base) (scheme char) (scheme cxr) (scheme file)
          (creme string) (creme regex) (creme extra) (creme hash-table) (creme time) (creme command) (creme file)
          (creme tempfile) (creme mail) (creme secure-random) (only (creme bytes) bytes->string))
  (begin
    ;; ================================================================== errors

    (define-record-type <mime-error>
      (make-mime-error kind message)
      mime-error?
      (kind mime-error-kind)
      (message mime-error-message))

    (define (raise-mime-error kind message) (raise (make-mime-error kind message)))

    ;; ================================================================== bytes

    (define replacement (integer->char #xFFFD))

    (define (range-args bv range)
      (values (if (pair? range) (car range) 0)
              (if (and (pair? range) (pair? (cdr range))) (cadr range) (bytevector-length bv))))

    ;; The bytes as text when every one is ASCII, else #f.
    (define (ascii-text bv start end)
      (let ((s (guard (e (#t #f)) (utf8->string bv start end))))
        (and s (= (string-length s) (- end start)) s)))

    (define (byte-list bv start end)
      (let loop ((i (- end 1)) (acc '()))
        (if (< i start) acc (loop (- i 1) (cons (bytevector-u8-ref bv i) acc)))))

    ;; Latin-1 text of bytes start..end: one character per byte ((creme bytes), one native pass).
    (define (bytes->latin1 bv . range)
      (let-values (((start end) (range-args bv range)))
        (bytes->string (if (and (= start 0) (= end (bytevector-length bv))) bv (bytevector-copy bv start end)))))

    (define (list->bytes xs)
      (let ((bv (make-bytevector (length xs) 0)))
        (let loop ((xs xs) (i 0))
          (if (null? xs)
              bv
              (begin (bytevector-u8-set! bv i (car xs)) (loop (cdr xs) (+ i 1)))))))

    (define (latin1->bytes s)
      (let ((u (string->utf8 s)))
        (if (= (bytevector-length u) (string-length s))
            u
            (list->bytes (map (lambda (c) (let ((n (char->integer c))) (if (< n 256) n 63))) (string->list s))))))

    (define (utf8-decode bv . range)
      (let-values (((start end) (range-args bv range)))
        (or (guard (e (#t #f)) (utf8->string bv start end))
            (utf8-decode-slow bv start end))))

    (define (utf8-decode-slow bv start n)
      (define (byte i) (bytevector-u8-ref bv i))
      (define (cont? i lo hi) (and (< i n) (<= lo (byte i) hi)))
      (let loop ((i start) (acc '()))
        (if (>= i n)
            (list->string (reverse acc))
            (let ((b (byte i)))
              (cond
                ((< b #x80) (loop (+ i 1) (cons (integer->char b) acc)))
                ((<= #xC2 b #xDF)
                 (if (cont? (+ i 1) #x80 #xBF)
                     (loop (+ i 2) (cons (integer->char (+ (* (- b #xC0) 64) (- (byte (+ i 1)) #x80))) acc))
                     (loop (+ i 1) (cons replacement acc))))
                ((<= #xE0 b #xEF)
                 (let ((lo (if (= b #xE0) #xA0 #x80)) (hi (if (= b #xED) #x9F #xBF)))
                   (cond ((not (cont? (+ i 1) lo hi)) (loop (+ i 1) (cons replacement acc)))
                         ((not (cont? (+ i 2) #x80 #xBF)) (loop (+ i 2) (cons replacement acc)))
                         (else (loop (+ i 3)
                                     (cons (integer->char (+ (* (- b #xE0) 4096) (* (- (byte (+ i 1)) #x80) 64)
                                                             (- (byte (+ i 2)) #x80)))
                                           acc))))))
                ((<= #xF0 b #xF4)
                 (let ((lo (if (= b #xF0) #x90 #x80)) (hi (if (= b #xF4) #x8F #xBF)))
                   (cond ((not (cont? (+ i 1) lo hi)) (loop (+ i 1) (cons replacement acc)))
                         ((not (cont? (+ i 2) #x80 #xBF)) (loop (+ i 2) (cons replacement acc)))
                         ((not (cont? (+ i 3) #x80 #xBF)) (loop (+ i 3) (cons replacement acc)))
                         (else (loop (+ i 4)
                                     (cons (integer->char (+ (* (- b #xF0) 262144) (* (- (byte (+ i 1)) #x80) 4096)
                                                             (* (- (byte (+ i 2)) #x80) 64) (- (byte (+ i 3)) #x80)))
                                           acc))))))
                (else (loop (+ i 1) (cons replacement acc))))))))

    ;; ------------------------------------------------------------------ charsets

    ;; encodings.normalize_encoding, lower-cased: runs of other characters than letters, digits and . become _.
    (define (normalize-charset name)
      (let* ((s (string-downcase name))
             (s (regexp-replace-all (regexp "[^a-z0-9.]+") "_" s)))
        (regexp-replace-all (regexp "^_+|_+$") "" s)))

    (define utf8-names '("utf_8" "utf8" "u8" "utf" "utf8_ucs2" "utf8_ucs4" "cp65001"))
    (define ascii-names '("ascii" "us_ascii" "us" "646" "ansi_x3.4_1968" "ansi_x3_4_1968" "ansi_x3.4_1986" "cp367"
                          "csascii" "ibm367" "iso646_us" "iso_646.irv_1991" "iso_ir_6"))
    (define latin1-names '("latin_1" "latin1" "latin" "l1" "iso_8859_1" "iso8859_1" "8859" "cp819" "iso_ir_100"
                           "ibm819" "csisolatin1" "iso_8859_1_1987"))
    (define cp1252-names '("cp1252" "windows_1252" "1252"))
    (define latin9-names '("iso8859_15" "iso_8859_15" "latin9" "latin_9" "l9"))

    (define cp1252-high
      (vector #x20AC #f #x201A #x0192 #x201E #x2026 #x2020 #x2021 #x02C6 #x2030 #x0160 #x2039 #x0152 #f #x017D #f
              #f #x2018 #x2019 #x201C #x201D #x2022 #x2013 #x2014 #x02DC #x2122 #x0161 #x203A #x0153 #f #x017E #x0178))
    (define latin9-changes '((#xA4 . #x20AC) (#xA6 . #x0160) (#xA8 . #x0161) (#xB4 . #x017D) (#xB8 . #x017E)
                             (#xBC . #x0152) (#xBD . #x0153) (#xBE . #x0178)))

    (define (byte-map-decode bv f)
      (or (ascii-text bv 0 (bytevector-length bv))
          (list->string (map (lambda (b) (let ((c (if (< b #x80) b (f b)))) (if c (integer->char c) replacement)))
                             (byte-list bv 0 (bytevector-length bv))))))

    (define (charset-decode bv charset)
      (let ((norm (normalize-charset charset)))
        (cond ((member norm utf8-names) (utf8-decode bv))
              ((member norm ascii-names) (byte-map-decode bv (lambda (b) #f)))
              ((member norm latin1-names) (bytes->latin1 bv))
              ((member norm cp1252-names)
               (byte-map-decode bv (lambda (b) (if (< b #xA0) (vector-ref cp1252-high (- b #x80)) b))))
              ((member norm latin9-names)
               (byte-map-decode bv (lambda (b) (let ((hit (assv b latin9-changes))) (if hit (cdr hit) b)))))
              (else (iconv-decode bv charset)))))

    ;; Any other charset through iconv(1); invalid input is dropped (-c), an unknown charset raises a mime error.
    (define charset-name-rx (regexp "^[A-Za-z0-9][A-Za-z0-9._:-]{0,39}\\z"))
    (define (iconv-decode bv charset)
      (define (unknown) (raise-mime-error 'unknown-charset (string-append "unknown encoding: " charset)))
      (if (not (regexp-matches? charset-name-rx charset))
          (unknown)
          (let* ((t (make-tempfile "mime-iconv"))
                 (path (tempfile-path t)))
            (tempfile-close! t)
            (dynamic-wind
              (lambda () #f)
              (lambda ()
                (let ((port (open-binary-output-file path)))
                  (write-bytevector bv port)
                  (close-port port))
                (let ((r (guard (e (#t #f))
                           (command-run "iconv" (list "-c" "-f" charset "-t" "UTF-8" path) 'timeout 30))))
                  (cond ((not r) (unknown))
                        ((and (not (eqv? (cdr (assq 'exit r)) 0))
                              (regexp-search (regexp "(?i)unsupported|not supported|cannot convert|invalid argument")
                                             (cdr (assq 'stderr r))))
                         (unknown))
                        (else (cdr (assq 'stdout r))))))
              (lambda () (tempfile-unlink! t))))))

    ;; ================================================================== base64

    (define b64-chars "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")
    (define b64-values
      (let ((v (make-vector 128 #f)))
        (let loop ((i 0))
          (when (< i 64)
            (vector-set! v (char->integer (string-ref b64-chars i)) i)
            (loop (+ i 1))))
        v))
    (define (b64-value c) (let ((n (char->integer c))) (and (< n 128) (vector-ref b64-values n))))

    (define (base64-encode-bytes bv)
      (let ((n (bytevector-length bv)) (out (open-output-string)))
        (define (put i) (write-char (string-ref b64-chars i) out))
        (let loop ((i 0))
          (cond ((<= (+ i 3) n)
                 (let ((a (bytevector-u8-ref bv i)) (b (bytevector-u8-ref bv (+ i 1))) (c (bytevector-u8-ref bv (+ i 2))))
                   (put (quotient a 4))
                   (put (+ (* (modulo a 4) 16) (quotient b 16)))
                   (put (+ (* (modulo b 16) 4) (quotient c 64)))
                   (put (modulo c 64))
                   (loop (+ i 3))))
                ((= (- n i) 2)
                 (let ((a (bytevector-u8-ref bv i)) (b (bytevector-u8-ref bv (+ i 1))))
                   (put (quotient a 4))
                   (put (+ (* (modulo a 4) 16) (quotient b 16)))
                   (put (* (modulo b 16) 4))
                   (write-string "=" out)))
                ((= (- n i) 1)
                 (let ((a (bytevector-u8-ref bv i)))
                   (put (quotient a 4))
                   (put (* (modulo a 4) 16))
                   (write-string "==" out)))))
        (get-output-string out)))

    ;; binascii.a2b_base64(s, strict_mode=#t) over a list of characters -> bytevector, #f where it raises.
    (define (a2b-base64-strict chars)
      (let loop ((cs chars) (quad 0) (left 0) (pads 0) (padding #f) (out '()))
        (if (null? cs)
            (and (= quad 0) (list->bytes (reverse out)))
            (let ((c (car cs)))
              (if (char=? c #\=)
                  (cond ((= quad 0) #f)
                        ((and (>= quad 2) (>= (+ quad pads 1) 4))
                         (if (pair? (cdr cs)) #f (list->bytes (reverse out))))
                        (else (loop (cdr cs) quad left (if (>= quad 2) (+ pads 1) pads) #t out)))
                  (let ((v (b64-value c)))
                    (cond ((not v) #f)
                          (padding #f)
                          (else (b64-step cs v quad left pads padding out loop)))))))))

    (define (b64-step cs v quad left pads padding out loop)
      (cond ((= quad 0) (loop (cdr cs) 1 v 0 padding out))
            ((= quad 1) (loop (cdr cs) 2 (modulo v 16) 0 padding (cons (+ (* left 4) (quotient v 16)) out)))
            ((= quad 2) (loop (cdr cs) 3 (modulo v 4) 0 padding (cons (+ (* left 16) (quotient v 4)) out)))
            (else (loop (cdr cs) 0 0 0 padding (cons (+ (* left 64) v) out)))))

    ;; binascii.a2b_base64(s, strict_mode=False) as Python 3.15 has it: every alphabet character is data (other
    ;; characters and "=" in between are skipped); a data length of 4n+1 fails, 4n+2 and 4n+3 need two or one "="
    ;; after the last data character.
    (define (a2b-base64-lenient chars)
      (let* ((data (filter b64-value chars))
             (q (modulo (length data) 4))
             (trailing-pads (let loop ((cs (reverse chars)) (n 0))
                              (cond ((null? cs) n)
                                    ((char=? (car cs) #\=) (loop (cdr cs) (+ n 1)))
                                    ((b64-value (car cs)) n)
                                    (else (loop (cdr cs) n))))))
        (and (not (= q 1))
             (or (= q 0) (>= trailing-pads (- 4 q)))
             (let loop ((cs data) (quad 0) (left 0) (pads 0) (padding #f) (out '()))
               (if (null? cs)
                   (list->bytes (reverse out))
                   (b64-step cs (b64-value (car cs)) quad left pads padding out loop))))))

    (define (padded-b64 s)
      (let ((pad (modulo (string-length s) 4)))
        (if (= pad 0) s (string-append s (substring "===" 0 (- 4 pad))))))

    (define (base64-decode-lenient s)
      (or (a2b-base64-strict (string->list (padded-b64 s)))
          (a2b-base64-lenient (string->list s))
          (a2b-base64-lenient (string->list (string-append s "==")))
          (latin1->bytes s)))

    ;; clean base64: groups of four, the last one padded; checked as one character run (a repeated group of four
    ;; overflows the regex engine's stack on megabytes) plus the length
    (define clean-b64-chars-rx (regexp "^[A-Za-z0-9+/]*+={0,2}\\z"))
    (define (clean-b64? p) (and (= 0 (remainder (string-length p) 4)) (regexp-matches? clean-b64-chars-rx p)))

    (define (base64-decoded-length s)
      (let ((p (padded-b64 s)))
        (if (clean-b64? p)
            (- (* 3 (quotient (string-length p) 4))
               (cond ((string-suffix? p "==") 2) ((string-suffix? p "=") 1) (else 0)))
            (bytevector-length (base64-decode-lenient s)))))

    ;; ================================================================== quoted-printable

    (define (hex-digit c)
      (cond ((char<=? #\0 c #\9) (- (char->integer c) 48))
            ((char<=? #\A c #\F) (- (char->integer c) 55))
            ((char<=? #\a c #\f) (- (char->integer c) 87))
            (else #f)))

    (define (qp-decode s)
      (let loop ((cs (string->list s)) (out '()))
        (cond
          ((null? cs) (list->bytes (reverse out)))
          ((char=? (car cs) #\=)
           (let ((rest (cdr cs)))
             (cond ((null? rest) (list->bytes (reverse out)))
                   ((or (char=? (car rest) #\newline) (char=? (car rest) #\return))
                    (let skip ((r rest))
                      (cond ((null? r) (loop r out))
                            ((char=? (car r) #\newline) (loop (cdr r) out))
                            (else (skip (cdr r))))))
                   ((char=? (car rest) #\=) (loop (cdr rest) (cons 61 out)))
                   ((and (pair? (cdr rest)) (hex-digit (car rest)) (hex-digit (cadr rest)))
                    (loop (cddr rest) (cons (+ (* 16 (hex-digit (car rest))) (hex-digit (cadr rest))) out)))
                   (else (loop rest (cons 61 out))))))
          (else (loop (cdr cs) (cons (char->integer (car cs)) out))))))

    (define (hex2 n) (string-upcase (string-pad (number->string n 16) 2 "0")))

    ;; Characters quoprimime leaves as they are in a body.
    (define (qp-body-safe? c)
      (let ((n (char->integer c)))
        (or (and (<= 32 n 126) (not (= n 61))) (= n 9) (= n 10) (= n 13))))

    ;; str.splitlines of a string whose only line breaks are \r and \n.
    (define (split-lines s)
      (if (string=? s "")
          '()
          (let ((parts (regexp-split (regexp "\r\n|\r|\n") s)))
            (if (and (pair? parts) (string=? (car (last-pair parts)) "") (regexp-search (regexp "[\r\n]\\z") s))
                (reverse (cdr (reverse parts)))
                parts))))

    (define (qp-encode-body body maxlinelen)
      (if (string=? body "")
          body
          (let* ((translated (apply string-append
                                    (map (lambda (c) (if (qp-body-safe? c) (string c) (string-append "=" (hex2 (char->integer c)))))
                                         (string->list body))))
                 (maxlinelen1 (- maxlinelen 1))
                 (soft-break "=\n")
                 (encoded '()))
            (define (append! s) (set! encoded (cons s encoded)))
            (for-each
              (lambda (line)
                (let* ((len (string-length line))
                       (laststart (- len 1 maxlinelen)))
                  (let loop ((start 0))
                    (if (<= start laststart)
                        (let ((stop (+ start maxlinelen1)))
                          (cond ((char=? (string-ref line (- stop 2)) #\=)
                                 (append! (substring line start (- stop 1)))
                                 (loop (- stop 2)))
                                ((char=? (string-ref line (- stop 1)) #\=)
                                 (append! (substring line start stop))
                                 (loop (- stop 1)))
                                (else
                                 (append! (string-append (substring line start stop) "="))
                                 (loop stop))))
                        (if (and (> len 0) (memv (string-ref line (- len 1)) '(#\space #\tab)))
                            (let* ((room (- start laststart))
                                   (last (string-ref line (- len 1)))
                                   (q (cond ((>= room 3) (string-append "=" (hex2 (char->integer last))))
                                            ((= room 2) (string-append (string last) soft-break))
                                            (else (string-append soft-break "=" (hex2 (char->integer last)))))))
                              (append! (string-append (substring line start (- len 1)) q)))
                            (append! (substring line start len)))))))
              (split-lines translated))
            (when (memv (string-ref translated (- (string-length translated) 1)) '(#\return #\newline))
              (append! ""))
            (string-join (reverse encoded) "\n"))))

    ;; ================================================================== headers (reading)

    (define wsp-chars '(#\space #\tab))
    (define fws-rx (regexp "^[\\s\x1c;-\x1f;]+"))
    (define ew-start-rx (regexp "^=\\?"))
    (define rfc2047-rx (regexp "=\\?[^?]*\\?[qQbB]\\?.*?\\?="))
    (define hexdigits "0123456789abcdefABCDEF")

    (define (q-decode text)      ; email._encoded_words.decode_q
      (let loop ((cs (string->list (string-replace text "_" " "))) (out '()))
        (cond ((null? cs) (list->bytes (reverse out)))
              ((and (char=? (car cs) #\=) (pair? (cdr cs)) (pair? (cddr cs))
                    (hex-digit (cadr cs)) (hex-digit (caddr cs)))
               (loop (cdddr cs) (cons (+ (* 16 (hex-digit (cadr cs))) (hex-digit (caddr cs))) out)))
              (else (loop (cdr cs) (cons (char->integer (car cs)) out))))))

    ;; An encoded word's text: ("text" . decoded) or ("raw" . byte string) when its bytes do not decode with its
    ;; charset (Python keeps them as surrogates and reads them as UTF-8 at the end); #f when it is no valid
    ;; encoded word (_InvalidEwError).
    (define (decode-ew ew)
      (let ((pieces (string-split ew "?")))
        (and (= (length pieces) 5)
             (let* ((charset (car (string-split (cadr pieces) "*")))
                    (cte (string-downcase (caddr pieces)))
                    (data (cadddr pieces)))
               (and (member cte '("q" "b"))
                    (let ((bytes (if (string=? cte "q") (q-decode data) (base64-decode-lenient data))))
                      (strict-decode bytes charset)))))))

    ;; bytes.decode(charset) without error handling: ("text" . s), or ("raw" . bytes) where it would fail.
    (define (strict-decode bv charset)
      (let ((norm (normalize-charset charset)))
        (cond ((member norm utf8-names)
               (let ((s (guard (e (#t #f)) (utf8->string bv))))
                 (if s (cons 'text s) (cons 'raw (bytes->latin1 bv)))))
              ((member norm ascii-names)
               (let ((s (ascii-text bv 0 (bytevector-length bv))))
                 (if s (cons 'text s) (cons 'raw (bytes->latin1 bv)))))
              ((or (member norm latin1-names) (member norm latin9-names))
               (cons 'text (charset-decode bv charset)))
              ((member norm cp1252-names) (cons 'text (charset-decode bv charset)))
              (else
               (guard (e ((mime-error? e) (cons 'raw (bytes->latin1 bv))))
                 (cons 'text (iconv-decode bv charset)))))))

    ;; get_encoded_word's split of a value starting with "=?": (values ew-text rest), or (values #f #f) when there
    ;; is no closing ?=.
    (define (split-ew value)
      (let* ((body (substring value 2 (string-length value)))
             (i (string-index-of body "?=")))
        (if (not i)
            (values #f #f)
            (let* ((tok (substring body 0 i))
                   (remstr (substring body (+ i 2) (string-length body))))
              (if (and (> (string-length remstr) 1)
                       (string-contains? hexdigits (string (string-ref remstr 0)))
                       (string-contains? hexdigits (string (string-ref remstr 1)))
                       (< (length (string-split tok "?")) 3))
                  (let ((j (string-index-of remstr "?=")))
                    (if j
                        (values (string-append tok "?=" (substring remstr 0 j)) (substring remstr (+ j 2) (string-length remstr)))
                        (values (string-append tok "?=" remstr) "")))
                  (values tok remstr))))))

    ;; get_unstructured, then _sanitize: a list of segments ('text . s) / ('raw . bytes) / ('fws . s) / ('ew ...).
    (define (unstructured-tokens value)
      (let loop ((value value) (tokens '()))
        (cond
          ((string=? value "") (reverse tokens))
          ((memv (string-ref value 0) wsp-chars)
           (let* ((m (regexp-search fws-rx value))
                  (ws (car m)))
             (loop (substring value (string-length ws) (string-length value)) (cons (cons 'fws ws) tokens))))
          (else
           (let-values (((ew-tok rest) (if (string-prefix? value "=?") (split-ew value) (values #f #f))))
             (let ((decoded (and ew-tok (decode-ew (string-append "=?" ew-tok "?=")))))
               (if decoded
                   (let* ((have-ws (and (pair? tokens) (eq? (caar tokens) 'fws)))
                          (tokens (if (and have-ws (pair? (cdr tokens)) (eq? (caadr tokens) 'ew))
                                      (cons (cons 'ewfws (cdar tokens)) (cdr tokens))
                                      tokens)))
                     (loop rest (cons (cons 'ew decoded) tokens)))
                   (let* ((valid-ew (not (and ew-tok (not decoded))))
                          (m (regexp-match-positions (regexp "[ \t]+") value))
                          (cut (if m (caar m) (string-length value)))
                          (tok (substring value 0 cut))
                          (tok (if (and valid-ew (regexp-search rfc2047-rx tok)
                                        (> (string-index-of value "=?") 0))
                                   (substring value 0 (string-index-of value "=?"))
                                   tok)))
                     (loop (substring value (string-length tok) (string-length value))
                           (cons (cons 'vtext tok) tokens))))))))))

    ;; Raw bytes in a header are read as UTF-8 (Python's surrogateescape, then _sanitize).
    (define (segments->string segs)
      (if (every (lambda (s) (or (eq? (car s) 'text) (ascii-only? (cdr s)))) segs)
          (apply string-append (map cdr segs))
          (utf8-decode
            (let ((parts (map (lambda (s) (if (eq? (car s) 'text) (string->utf8 (cdr s)) (latin1->bytes (cdr s)))) segs)))
              (apply bytevector-append parts)))))

    (define (ascii-only? s) (= (bytevector-length (string->utf8 s)) (string-length s)))

    (define (decode-header-words value)
      (segments->string
        (filter-map (lambda (t)
                      (case (car t)
                        ((ewfws) #f)
                        ((ew) (if (eq? (cadr t) 'text) (cons 'text (cddr t)) (cons 'raw (cddr t))))
                        (else (cons 'raw (cdr t)))))
                    (unstructured-tokens value))))

    (define (collapse-ws s) (string-trim (regexp-replace-all (regexp "[\\s\x1c;-\x1f;]+") " " s)))

    ;; ------------------------------------------------------------------ addresses

    (define specials "()<>@,:;.\\\"[]")
    (define (has-specials? s) (any (lambda (c) (string-contains? specials (string c))) (string->list s)))
    (define (quote-string s) (string-append "\"" (string-replace (string-replace s "\\" "\\\\") "\"" "\\\"") "\""))

    ;; The items of an address list: split at commas outside "quotes", <angles> and (comments).
    (define (address-items s)
      (let loop ((cs (string->list s)) (cur '()) (items '()) (q #f) (angle 0) (paren 0))
        (cond ((null? cs) (reverse (cons (list->string (reverse cur)) items)))
              ((and q (char=? (car cs) #\\) (pair? (cdr cs)))
               (loop (cddr cs) (cons (cadr cs) (cons (car cs) cur)) items q angle paren))
              ((char=? (car cs) #\") (loop (cdr cs) (cons (car cs) cur) items (not q) angle paren))
              (q (loop (cdr cs) (cons (car cs) cur) items q angle paren))
              ((char=? (car cs) #\() (loop (cdr cs) (cons (car cs) cur) items q angle (+ paren 1)))
              ((and (char=? (car cs) #\)) (> paren 0)) (loop (cdr cs) (cons (car cs) cur) items q angle (- paren 1)))
              ((> paren 0) (loop (cdr cs) (cons (car cs) cur) items q angle paren))
              ((char=? (car cs) #\<) (loop (cdr cs) (cons (car cs) cur) items q (+ angle 1) paren))
              ((and (char=? (car cs) #\>) (> angle 0)) (loop (cdr cs) (cons (car cs) cur) items q (- angle 1) paren))
              ((and (char=? (car cs) #\,) (= angle 0))
               (loop (cdr cs) '() (cons (list->string (reverse cur)) items) q angle paren))
              (else (loop (cdr cs) (cons (car cs) cur) items q angle paren)))))

    (define (strip-comments s) (regexp-replace-all (regexp "\\([^()]*\\)") " " s))

    (define group-rx (regexp "^\\s*([^:<>@\",]+):\\s*;?\\s*$"))

    ;; One address as str(Address) writes it, or #f for an empty item.
    (define (render-address item)
      (let ((trimmed (string-trim item)))
        (cond
          ((string=? trimmed "") #f)
          ((regexp-search group-rx trimmed)
           => (lambda (m) (let ((name (collapse-ws (decode-header-words (cadr m)))))
                            (string-append (if (has-specials? name) (quote-string name) name) ":;"))))
          ((string-contains? (strip-comments trimmed) "<")
           (let* ((pa (parse-address trimmed))
                  (name (collapse-ws (decode-header-words (strip-comments (car pa)))))
                  (addr (cdr pa)))
             (cond ((string=? name "") addr)
                   (else (string-append (if (has-specials? name) (quote-string name) name)
                                        " <" addr ">")))))
          (else (let ((pa (parse-address trimmed))) (cdr pa))))))

    (define (address-list-display value)
      (string-join (filter-map render-address (address-items value)) ", "))

    ;; ------------------------------------------------------------------ dates

    (define month-names '("jan" "feb" "mar" "apr" "may" "jun" "jul" "aug" "sep" "oct" "nov" "dec"
                          "january" "february" "march" "april" "may" "june" "july" "august" "september" "october"
                          "november" "december"))
    (define day-names '("mon" "tue" "wed" "thu" "fri" "sat" "sun"))
    (define zone-table '(("UT" . 0) ("UTC" . 0) ("GMT" . 0) ("Z" . 0) ("AST" . -400) ("ADT" . -300) ("EST" . -500)
                         ("EDT" . -400) ("CST" . -600) ("CDT" . -500) ("MST" . -700) ("MDT" . -600) ("PST" . -800)
                         ("PDT" . -700)))

    (define (index-of x xs)
      (let loop ((xs xs) (i 0)) (cond ((null? xs) #f) ((equal? (car xs) x) i) (else (loop (cdr xs) (+ i 1))))))

    ;; int(s) for ASCII digits (with Python's _ between them), or #f
    (define int-rx (regexp "^\\s*[+-]?[0-9]+(?:_[0-9]+)*\\s*$"))
    (define (int-of s)
      (and (regexp-matches? int-rx s)
           (let ((t (string-replace (string-trim s) "_" "")))
             (string->number (if (string-prefix? t "+") (substring t 1 (string-length t)) t)))))
    ;; str.split(): words between Python's whitespace
    (define (py-space? c)
      (let ((n (char->integer c)))
        (or (<= 9 n 13) (<= 28 n 32) (= n #x85) (= n #xa0) (= n #x1680) (<= #x2000 n #x200a) (= n #x2028)
            (= n #x2029) (= n #x202f) (= n #x205f) (= n #x3000))))
    (define (words s)
      (let loop ((cs (string->list s)) (word '()) (out '()))
        (define (flush) (if (null? word) out (cons (list->string (reverse word)) out)))
        (cond ((null? cs) (reverse (flush)))
              ((py-space? (car cs)) (loop (cdr cs) '() (flush)))
              (else (loop (cdr cs) (cons (car cs) word) out)))))
    (define (last-char s) (string-ref s (- (string-length s) 1)))
    (define (drop-last s) (substring s 0 (- (string-length s) 1)))
    (define (strip-comma s) (if (and (> (string-length s) 0) (char=? (last-char s) #\,)) (drop-last s) s))
    (define (last-index-of s ch)
      (let loop ((i (- (string-length s) 1)))
        (cond ((< i 0) #f) ((char=? (string-ref s i) ch) i) (else (loop (- i 1))))))

    ;; email._parseaddr._parsedate_tz -> (yy mm dd hh mi ss tz) with tz in seconds or #f (-0000), or #f.
    (define (parsedate-tz data)
      (let ((ws (words data)))
        (and (pair? ws) (parsedate-fields (date-split-tz (date-rfc850 (date-strip-day ws)))))))

    (define (date-strip-day ws)
      (cond ((or (string-suffix? (car ws) ",") (member (string-downcase (car ws)) day-names)) (cdr ws))
            ((last-index-of (car ws) #\,)
             => (lambda (i) (cons (substring (car ws) (+ i 1) (string-length (car ws))) (cdr ws))))
            (else ws)))

    (define (date-rfc850 data)
      (if (= (length data) 3)
          (let ((stuff (string-split (car data) "-")))
            (if (= (length stuff) 3) (append stuff (cdr data)) data))
          data))

    (define (date-split-tz data)
      (if (= (length data) 4)
          (let* ((s (list-ref data 3))
                 (i (or (string-index-of s "+") (string-index-of s "-"))))
            (if (and i (> i 0))
                (append (take data 3) (list (substring s 0 i) (substring s i (string-length s))))
                (append data (list ""))))
          data))

    (define (parsedate-fields data)
      (and (>= (length data) 5)
           (let ((dd (list-ref data 0)) (mm (string-downcase (list-ref data 1))) (yy (list-ref data 2))
                 (tm (list-ref data 3)) (tz (list-ref data 4)))
             (and (not (string=? dd "")) (not (string=? mm "")) (not (string=? yy ""))
                  (cond ((member mm month-names) (parsedate-month dd mm yy tm tz))
                        ((member (string-downcase dd) month-names) (parsedate-month mm (string-downcase dd) yy tm tz))
                        (else #f))))))

    (define (parsedate-month dd mm yy tm tz)
      (let* ((mon (let ((m (+ (index-of mm month-names) 1))) (if (> m 12) (- m 12) m)))
             (dd (strip-comma dd))
             (swap (let ((i (string-index-of yy ":"))) (and i (> i 0))))
             (yy1 (if swap tm yy))
             (tm (if swap yy tm))
             (yy (strip-comma yy1)))
        (and (not (and (not (string=? yy1 "")) (string=? yy "")))
             (let* ((digit (and (> (string-length yy) 0) (char-numeric? (string-ref yy 0))))
                    (yy2 (if digit yy tz))
                    (tz (if digit tz yy))
                    (tm (strip-comma tm))
                    (parts (string-split tm ":"))
                    (parts (cond ((memv (length parts) '(2 3)) parts)
                                 ((and (= (length parts) 1) (string-contains? tm "."))
                                  (let ((p (string-split tm "."))) (and (memv (length p) '(2 3)) p)))
                                 (else #f))))
               (and parts (parsedate-numbers mon (int-of yy2) (int-of dd) (int-of (car parts)) (int-of (cadr parts))
                                             (if (= (length parts) 3) (int-of (caddr parts)) 0) tz))))))

    (define (parsedate-numbers mon yy dd hh mi ss tz)
      (and yy dd hh mi ss
           (let* ((yy (cond ((>= yy 100) yy) ((> yy 68) (+ yy 1900)) (else (+ yy 2000))))
                  (named (assoc (string-upcase tz) zone-table))
                  (n (if named (cdr named) (int-of tz)))
                  (off (if (and n (= n 0) (not named) (string-prefix? (string-trim tz) "-")) #f n)))
             (list yy mon dd hh mi ss
                   (and off (let ((sign (if (< off 0) -1 1)) (a (abs off)))
                              (* sign (+ (* 3600 (quotient a 100)) (* 60 (modulo a 100))))))))))

    (define (leap? y) (and (= 0 (modulo y 4)) (or (not (= 0 (modulo y 100))) (= 0 (modulo y 400)))))
    (define (days-in-month y m) (case m ((1 3 5 7 8 10 12) 31) ((4 6 9 11) 30) (else (if (leap? y) 29 28))))
    (define (days-from-civil y m d)
      (let* ((y (if (<= m 2) (- y 1) y))
             (era (floor-quotient y 400))
             (yoe (- y (* era 400)))
             (mp (modulo (+ m 9) 12))
             (doy (+ (quotient (+ (* 153 mp) 2) 5) (- d 1)))
             (doe (+ (* yoe 365) (quotient yoe 4) (- (quotient yoe 100)) doy)))
        (+ (* era 146097) doe -719468)))

    (define week-days '("Mon" "Tue" "Wed" "Thu" "Fri" "Sat" "Sun"))
    (define month-abbrevs '("Jan" "Feb" "Mar" "Apr" "May" "Jun" "Jul" "Aug" "Sep" "Oct" "Nov" "Dec"))
    (define (pad2 n) (string-pad (number->string n) 2 "0"))
    (define (pad4 n) (string-pad (number->string n) 4 "0"))

    ;; str(DateHeader): utils.format_datetime(parsedate_to_datetime(value)), or the value when that raises.
    (define (date-display value)
      (let ((p (parsedate-tz value)))
        (if (not p)
            value
            (let ((yy (list-ref p 0)) (mm (list-ref p 1)) (dd (list-ref p 2)) (hh (list-ref p 3))
                  (mi (list-ref p 4)) (ss (list-ref p 5)) (tz (list-ref p 6)))
              (if (not (and (<= 1 yy 9999) (<= 1 dd (days-in-month yy mm)) (<= 0 hh 23) (<= 0 mi 59) (<= 0 ss 59)
                            (or (not tz) (< (abs tz) 86400))))
                  value
                  (let ((wd (modulo (+ (days-from-civil yy mm dd) 3) 7)))
                    (string-append (list-ref week-days wd) ", " (pad2 dd) " " (list-ref month-abbrevs (- mm 1)) " "
                                   (pad4 yy) " " (pad2 hh) ":" (pad2 mi) ":" (pad2 ss) " "
                                   (if tz
                                       (let* ((a (abs tz)) (h (quotient a 3600)) (m (quotient (modulo a 3600) 60))
                                              (s (modulo a 60)))
                                         (string-append (if (< tz 0) "-" "+") (pad2 h) (pad2 m) (if (> s 0) (pad2 s) "")))
                                       "-0000"))))))))

    ;; ------------------------------------------------------------------ str(msg[name])

    (define address-headers '("from" "to" "cc" "bcc" "reply-to" "sender" "resent-from" "resent-to" "resent-cc"
                              "resent-bcc" "resent-sender"))
    (define date-headers '("date" "resent-date" "orig-date"))
    (define raw-headers '("message-id" "in-reply-to" "references" "mime-version" "content-transfer-encoding"))

    ;; Raw header text with its 8-bit bytes read as UTF-8 (BaseHeader's _sanitize).
    (define (sanitize-raw s) (segments->string (list (cons 'raw s))))

    (define (header-display name value)
      (let ((lname (string-downcase name)))
        (cond ((member lname address-headers) (address-list-display value))
              ((member lname date-headers) (sanitize-raw (date-display value)))
              ((member lname '("content-type" "content-disposition"))
               (let ((pm (parse-mime-value value)))
                 (string-append (car pm)
                                (apply string-append
                                       (map (lambda (p) (if (string=? (cdr p) "")
                                                            (string-append "; " (car p))
                                                            (string-append "; " (car p) "=" (quote-string (cdr p)))))
                                            (cdr pm))))))
              ((member lname raw-headers) (sanitize-raw value))
              (else (decode-header-words value)))))

    ;; ================================================================== messages

    (define-record-type <part>
      (make-part headers body children default-type)
      part?
      (headers part-headers)
      (body part-body)
      (children part-children-raw)
      (default-type part-default-type))

    (define (part-children p) (or (part-children-raw p) '()))
    (define (part-multipart? p) (and (part-children-raw p) #t))
    (define (walk-parts p) (cons p (append-map walk-parts (part-children p))))

    (define (part-header p name)
      (let ((l (string-downcase name)))
        (let loop ((hs (part-headers p)))
          (cond ((null? hs) #f)
                ((string=? (string-downcase (caar hs)) l) (cdar hs))
                (else (loop (cdr hs)))))))

    (define header-line-rx (regexp "^(?:From |[!-9;-~]*:|[\t ])"))
    (define line-rx (regexp "[^\r\n]*(?:\r\n|\r|\n)|[^\r\n]+$"))
    (define crlf-rx (regexp "[\r\n]"))
    (define nl-eol-rx (regexp "(?:\r\n|\r|\n)\\z"))
    (define (strip-eol s) (regexp-replace nl-eol-rx "" s))

    ;; feedparser's _parse_headers + policy.default's header_source_parse/header_fetch_parse: the header lines
    ;; (with their line ends) -> ((name . value) ...), line breaks removed, leading blanks of the value stripped.
    (define (parse-header-lines lines)
      (define (finish name pieces acc)
        (if name
            (cons (cons name (regexp-replace (regexp "^[ \t]+") ""
                                             (regexp-replace-all crlf-rx "" (apply string-append (reverse pieces)))))
                  acc)
            acc))
      (let loop ((lines lines) (n 0) (name #f) (pieces '()) (acc '()))
        (if (null? lines)
            (reverse (finish name pieces acc))
            (let ((line (car lines)))
              (cond ((memv (string-ref line 0) wsp-chars)
                     (loop (cdr lines) (+ n 1) name (if name (cons line pieces) pieces) acc))
                    ((string-prefix? line "From ")
                     (loop (cdr lines) (+ n 1) #f '() (finish name pieces acc)))
                    (else
                     (let ((i (string-index-of line ":")))
                       (if (= i 0)
                           (loop (cdr lines) (+ n 1) #f '() (finish name pieces acc))
                           (loop (cdr lines) (+ n 1) (substring line 0 i)
                                 (list (substring line (+ i 1) (string-length line)))
                                 (finish name pieces acc))))))))))

    (define (sum-lengths xs) (let loop ((xs xs) (n 0)) (if (null? xs) n (loop (cdr xs) (+ n (string-length (car xs)))))))

    ;; A message (byte string) -> part. default-type: "text/plain", or "message/rfc822" inside multipart/digest.
    (define (parse-message s . options)
      (let* ((default-type (if (pair? options) (car options) "text/plain"))
             (m (regexp-match-positions (regexp "\r?\n\r?\n|^\r?\n") s))
             ;; the head: up to and with the line end before the empty line
             (head (if m
                       (let ((sep (substring s (caar m) (cdar m))))
                         (if (= (caar m) 0) "" (substring s 0 (+ (caar m) (if (string-prefix? sep "\r\n") 2 1)))))
                       s))
             (lines (map car (regexp-extract line-rx head)))
             (header-lines (let loop ((ls lines) (acc '()))
                             (if (and (pair? ls) (regexp-search header-line-rx (car ls)))
                                 (loop (cdr ls) (cons (car ls) acc))
                                 (reverse acc))))
             ;; "From " as the last header line is the body's first line (feedparser)
             (header-lines (if (and (> (length header-lines) 1) (= (length header-lines) (length lines))
                                    (not m) (string-prefix? (car (last-pair header-lines)) "From "))
                               (reverse (cdr (reverse header-lines)))
                               header-lines))
             (body (cond ((< (length header-lines) (length lines))
                          ;; a line that is no header: the body starts there (MissingHeaderBodySeparatorDefect)
                          (substring s (sum-lengths header-lines) (string-length s)))
                         (m (substring s (cdar m) (string-length s)))
                         (else "")))
             (headers (parse-header-lines header-lines))
             (p0 (make-part headers body #f default-type))
             (ctype (part-content-type p0)))
        (cond
          ((string-prefix? ctype "multipart/")
           (let ((boundary (part-boundary p0)))
             (if (not boundary)
                 p0
                 (split-multipart headers body boundary default-type (string=? ctype "multipart/digest")))))
          ((and (string-prefix? ctype "message/") (not (string=? ctype "message/delivery-status")))
           (make-part headers #f (list (parse-message body)) default-type))
          (else p0))))

    ;; The last line end of a part's payload belongs to the boundary after it.
    ;; (feedparser strips it from the message it created last: a message/* part's inner message, never a
    ;; multipart, even one whose boundary is missing.)
    (define (strip-leaf-eol p)
      (cond ((string-prefix? (part-content-type p) "multipart/") p)
            ((part-multipart? p)
             (make-part (part-headers p) #f (map strip-leaf-eol (part-children p)) (part-default-type p)))
            ((string? (part-body p))
             (make-part (part-headers p) (strip-eol (part-body p)) #f (part-default-type p)))
            (else p)))

    (define (split-multipart headers body boundary default-type digest?)
      (let* ((rx (regexp (string-append "(?m)^--" (regexp-quote boundary) "(--)?[ \t]*(?:\r\n|\r|\n|$)")))
             (child-type (if digest? "message/rfc822" "text/plain"))
             (len (string-length body)))
        ;; the boundary lines: (start end close?) ...
        (let scan ((from 0) (marks '()))
          (let ((m (and (< from len) (regexp-match-positions rx body from))))
            (if (and m (< (caar m) len))
                (scan (max (cdar m) (+ (caar m) 1)) (cons (list (caar m) (cdar m) (and (cadr m) #t)) marks))
                (let ((marks (reverse marks)))
                  (if (or (null? marks) (caddr (car marks)))
                      ;; no start boundary: everything before the close boundary (or all) is the payload
                      (make-part headers (if (null? marks) body (substring body 0 (car (car marks)))) #f default-type)
                      (let loop ((marks marks) (children '()))
                        ;; repeated boundary lines (of any kind) are skipped
                        (let* ((start (cadr (car marks)))
                               (next (and (pair? (cdr marks)) (cadr marks))))
                          (if (and next (= (car next) start))
                              (loop (cdr marks) children)
                              (let* ((end (if next (car next) len))
                                     (child (strip-leaf-eol (parse-message (substring body start end) child-type)))
                                     (children (cons child children)))
                                (if (and next (not (caddr next)))
                                    (loop (cdr marks) children)
                                    (make-part headers #f (reverse children) default-type)))))))))))))

    ;; ------------------------------------------------------------------ parameters

    ;; The value of a Content-Type or Content-Disposition header as policy.default reads it: (type-text . params),
    ;; params ((name . value) ...) with names lower-cased, quoted values unquoted, encoded words inside quotes
    ;; decoded, RFC 2231 sections joined and decoded, comments dropped, a repeated name ignored.
    (define tspecials "()<>@,;:\\\"/[]?=")

    (define (split-semicolons s)
      (let loop ((cs (string->list s)) (cur '()) (items '()) (q #f) (paren 0))
        (cond ((null? cs) (reverse (cons (list->string (reverse cur)) items)))
              ((and q (char=? (car cs) #\\) (pair? (cdr cs)))
               (loop (cddr cs) (cons (cadr cs) (cons (car cs) cur)) items q paren))
              ((char=? (car cs) #\") (loop (cdr cs) (cons (car cs) cur) items (not q) paren))
              (q (loop (cdr cs) (cons (car cs) cur) items q paren))
              ((char=? (car cs) #\() (loop (cdr cs) cur items q (+ paren 1)))
              ((and (char=? (car cs) #\)) (> paren 0)) (loop (cdr cs) cur items q (- paren 1)))
              ((> paren 0) (loop (cdr cs) cur items q paren))
              ((char=? (car cs) #\;) (loop (cdr cs) '() (cons (list->string (reverse cur)) items) q paren))
              (else (loop (cdr cs) (cons (car cs) cur) items q paren)))))

    ;; A parameter value: a quoted string (escapes undone, encoded words decoded) or a token.
    (define (param-value v)
      (let ((v (string-trim v)))
        (if (string-prefix? v "\"")
            (let loop ((cs (cdr (string->list v))) (out '()))
              (cond ((or (null? cs) (char=? (car cs) #\")) (decode-header-words (list->string (reverse out))))
                    ((and (char=? (car cs) #\\) (pair? (cdr cs))) (loop (cddr cs) (cons (cadr cs) out)))
                    (else (loop (cdr cs) (cons (car cs) out)))))
            (let loop ((cs (string->list v)) (out '()))
              (if (or (null? cs) (char-whitespace? (car cs)) (string-contains? tspecials (string (car cs))))
                  (list->string (reverse out))
                  (loop (cdr cs) (cons (car cs) out)))))))

    (define section-rx (regexp "^([^*]+)\\*(?:([0-9]+)(\\*)?)?$"))

    (define (parse-mime-value value)
      (let* ((items (split-semicolons value))
             (ctype (string-trim (car items)))
             ;; ((name section extended? value) ...) in order
             (raw (filter-map
                    (lambda (item)
                      (let ((i (string-index-of item "=")))
                        (and i
                             (let* ((name (string-downcase (string-trim (substring item 0 i))))
                                    (val (substring item (+ i 1) (string-length item)))
                                    (m (regexp-search section-rx name)))
                               (and (not (string=? name ""))
                                    (if m
                                        (let ((extended (or (not (caddr m)) (and (cadddr m) #t))))
                                          (list (cadr m) (if (caddr m) (string->number (caddr m)) 0) extended
                                                (if extended (string-trim val) (param-value val))))
                                        (list name 0 #f (param-value val))))))))
                    (cdr items)))
             (names (let loop ((rs raw) (seen '()))
                      (cond ((null? rs) (reverse seen))
                            ((member (caar rs) seen) (loop (cdr rs) seen))
                            (else (loop (cdr rs) (cons (caar rs) seen)))))))
        (cons ctype
              (map (lambda (name)
                     (let* ((parts (list-sort-by cadr (filter (lambda (r) (string=? (car r) name)) raw)))
                            (first (car parts))
                            (parts (if (and (not (caddr first)) (pair? (cdr parts)) (= (cadr (cadr parts)) 0))
                                       (list first)
                                       parts))
                            (charset (and (caddr first)
                                          (let ((pieces (string-split (cadddr first) "'")))
                                            (and (>= (length pieces) 3) (car pieces))))))
                       (cons name
                             (let loop ((parts parts) (i 0) (out '()))
                               (cond
                                 ((null? parts) (apply string-append (reverse out)))
                                 ((and (not (= (cadr (car parts)) i)) (not (caddr (car parts))))
                                  (loop (cdr parts) i out))
                                 ((caddr (car parts))
                                  (let* ((v (cadddr (car parts)))
                                         (v (if (and (eq? (car parts) first) charset)
                                                (let ((pieces (string-split v "'"))) (string-join (cddr pieces) "'"))
                                                v))
                                         (v (if (string-prefix? v "\"") (param-value v) v))
                                         (bytes (latin1->bytes (percent-decode v))))
                                    (loop (cdr parts) (+ i 1)
                                          (cons (guard (e ((mime-error? e) (utf8-decode bytes)))
                                                  (charset-decode bytes (if (and charset (not (string=? charset ""))) charset "us-ascii")))
                                                out))))
                                 (else (loop (cdr parts) (+ i 1) (cons (cadddr (car parts)) out))))))))
                   names))))

    ;; percent-decoding into a byte string (urllib.parse.unquote_to_bytes)
    (define (percent-decode s)
      (let loop ((cs (string->list s)) (out '()))
        (cond ((null? cs) (list->string (reverse out)))
              ((and (char=? (car cs) #\%) (pair? (cdr cs)) (pair? (cddr cs)) (hex-digit (cadr cs)) (hex-digit (caddr cs)))
               (loop (cdddr cs) (cons (integer->char (+ (* 16 (hex-digit (cadr cs))) (hex-digit (caddr cs)))) out)))
              (else (loop (cdr cs) (cons (car cs) out))))))

    (define (list-sort-by key xs)
      ;; stable insertion sort (short lists)
      (let insert-all ((xs xs) (out '()))
        (if (null? xs)
            (reverse out)
            (insert-all (cdr xs)
                        (let ins ((out out))
                          ;; out is kept in descending order, reversed at the end
                          (cond ((null? out) (list (car xs)))
                                ((<= (key (car out)) (key (car xs))) (cons (car xs) out))
                                (else (cons (car out) (ins (cdr out))))))))))

    (define (part-params p header)
      (let ((v (part-header p header)))
        (and v (cdr (parse-mime-value v)))))

    (define (part-param p name . header)
      (let ((ps (part-params p (if (pair? header) (car header) "content-type"))))
        (and ps (let ((hit (assoc (string-downcase name) ps))) (and hit (cdr hit))))))

    (define (part-content-type p)
      (let ((v (part-header p "content-type")))
        (if (not v)
            (part-default-type p)
            (let ((ctype (string-downcase (car (parse-mime-value v)))))
              (if (= (length (string-split ctype "/")) 2) ctype "text/plain")))))

    (define (part-boundary p)
      (let ((b (part-param p "boundary")))
        (and b (regexp-replace (regexp "\\s+$") "" b))))

    (define (part-content-disposition p)
      (let ((v (part-header p "content-disposition")))
        (and v (string-downcase (car (parse-mime-value v))))))

    (define (part-filename p)
      (let ((f (or (part-param p "filename" "content-disposition") (part-param p "name" "content-type"))))
        (and f (string-trim f))))

    (define (part-charset p)
      (let ((c (part-param p "charset")))
        (and c (ascii-only? c) (string-downcase c))))

    ;; ------------------------------------------------------------------ payloads

    (define (part-cte p)
      (let ((v (part-header p "content-transfer-encoding")))
        (if v (string-downcase (string-trim (decode-header-words v))) "")))

    (define (b64-payload body) (regexp-replace-all (regexp "[\r\n]") "" body))

    (define (part-payload p)
      (and (not (part-multipart? p))
           (let ((body (or (part-body p) "")) (cte (part-cte p)))
             (cond ((string=? cte "quoted-printable") (qp-decode body))
                   ((string=? cte "base64") (base64-decode-lenient (b64-payload body)))
                   (else (latin1->bytes body))))))

    (define (part-payload-length p)
      (and (not (part-multipart? p))
           (let ((body (or (part-body p) "")) (cte (part-cte p)))
             (cond ((string=? cte "base64") (base64-decoded-length (b64-payload body)))
                   ((string=? cte "quoted-printable") (bytevector-length (qp-decode body)))
                   (else (string-length body))))))

    ;; msg.get_content() for text: decoded with the charset parameter (default ASCII), errors replaced.
    (define (part-text p)
      (charset-decode (part-payload p) (or (part-param p "charset") "ASCII")))

    ;; ================================================================== writing

    (define maxlen 78)
    (define (ascii-string? s) (every (lambda (c) (< (char->integer c) 128)) (string->list s)))

    ;; email._encoded_words.encode(text, charset="utf-8"): q or b, whichever is shorter (q unless 5 longer).
    (define q-safe "-!*+/ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
    (define (q-encode-byte b)
      (cond ((= b 32) "_")
            ((and (< b 128) (string-contains? q-safe (string (integer->char b)))) (string (integer->char b)))
            (else (string-append "=" (hex2 b)))))
    (define (ew-encode text)
      (let* ((bytes (byte-list (string->utf8 text) 0 (bytevector-length (string->utf8 text))))
             (q (apply string-append (map q-encode-byte bytes)))
             (n (length bytes))
             (blen (* 4 (quotient (+ n 2) 3))))
        (if (< (- (string-length q) blen) 5)
            (string-append "=?utf-8?q?" q "?=")
            (string-append "=?utf-8?b?" (base64-encode-bytes (string->utf8 text)) "?="))))

    ;; ------------------------------------------------------------------ folding (email._header_value_parser)
    ;;
    ;; A port of _refold_parse_tree / _refold_with_ew / _refold_without_ew / _fold_as_ew over token trees built
    ;; the way Python's parser builds them for the values the scripts write (unstructured text, address lists of
    ;; `"Name" <addr>` and `addr`, message ids). A token: #(kind type str children ew-allowed break combine);
    ;; kind 'T (terminal) or 'L (token list).

    (define (tok-kind t) (vector-ref t 0))
    (define (tok-type t) (vector-ref t 1))
    (define (tok-str t) (vector-ref t 2))
    (define (tok-children t) (vector-ref t 3))
    (define (tok-ew? t) (vector-ref t 4))
    (define (tok-break? t) (vector-ref t 5))
    (define (tok-combine? t) (vector-ref t 6))
    (define (terminal? t) (eq? (tok-kind t) 'T))

    (define (term type s . flags)        ; flags: ew-allowed break
      (vector 'T type s #f (if (pair? flags) (car flags) #t) (if (and (pair? flags) (pair? (cdr flags))) (cadr flags) #t) #t))
    (define (tlist type children . flags) ; flags: ew-allowed combine str
      (vector 'L type
              (if (and (pair? flags) (pair? (cdr flags)) (pair? (cddr flags)))
                  (caddr flags)
                  (apply string-append (map tok-str children)))
              children
              (if (pair? flags) (car flags) #t) #t
              (if (and (pair? flags) (pair? (cdr flags))) (cadr flags) #t)))

    (define (startswith-fws? t)
      (if (terminal? t)
          (and (string=? (tok-type t) "fws") (> (string-length (tok-str t)) 0)
               (memv (string-ref (tok-str t) 0) wsp-chars) #t)
          (and (pair? (tok-children t)) (startswith-fws? (car (tok-children t))))))

    (define (contains-type? t type)
      (or (string=? (tok-type t) type)
          (and (not (terminal? t)) (any (lambda (c) (contains-type? c type)) (tok-children t)))))

    (define specials-nl "()<>@,:;.\\\"[]\r\n")
    (define (has-any? s chars) (any (lambda (c) (string-contains? chars (string c))) (string->list s)))

    ;; The folded lines: a box holding them reversed (car: the last line).
    (define (lines-new) (list (list "")))
    (define (lines-empty? b) (null? (car b)))
    (define (last-line b) (car (car b)))
    (define (set-last! b s) (set-car! b (cons s (cdr (car b)))))
    (define (add-line! b s) (set-car! b (cons s (car b))))
    (define (lines->list b) (reverse (car b)))

    (define (steal-wsp! b)
      (if (and (not (lines-empty? b)) (> (string-length (last-line b)) 0)
               (memv (last-char (last-line b)) wsp-chars))
          (let ((wsp (string (last-char (last-line b)))))
            (set-last! b (drop-last (last-line b)))
            (when (string=? (last-line b) "") (set-car! b (cdr (car b))))
            wsp)
          ""))

    (define (rstrip-wsp s) (regexp-replace (regexp "[ \t]+\\z") "" s))
    (define (strip-wsp s) (regexp-replace (regexp "\\A[ \t]+") "" (rstrip-wsp s)))
    (define (safe-substring s from) (if (>= from (string-length s)) "" (substring s from (string-length s))))

    ;; Text with encoded words decoded, other text kept (str(get_unstructured(text)) on a str).
    (define (decode-header-text value)
      (apply string-append
             (filter-map (lambda (t)
                           (case (car t)
                             ((ewfws) #f)
                             ((ew) (if (eq? (cadr t) 'text) (cddr t) (utf8-decode (latin1->bytes (cddr t)))))
                             (else (cdr t))))
                         (unstructured-tokens value))))

    (define (fold-as-ew! to-encode b last-ew combine? last-word-is-ew)
      (let* ((to-encode
               (cond ((and last-ew combine?)
                      (let ((text (decode-header-text (string-append (safe-substring (last-line b) last-ew) to-encode))))
                        (set-last! b (substring (last-line b) 0 (min last-ew (string-length (last-line b)))))
                        text))
                     (last-word-is-ew
                      (let* ((line (last-line b))
                             (without (rstrip-wsp line))
                             (leading (substring line (string-length without) (string-length line))))
                        (set-last! b (string-append without (if (string=? leading "") "" " ")))
                        (string-append leading to-encode)))
                     ((memv (string-ref to-encode 0) wsp-chars)
                      (when (= (string-length (last-line b)) maxlen) (add-line! b (steal-wsp! b)))
                      (set-last! b (string-append (last-line b) (string (string-ref to-encode 0))))
                      (substring to-encode 1 (string-length to-encode)))
                     (else to-encode)))
             (trailing (if (and (> (string-length to-encode) 0) (memv (last-char to-encode) wsp-chars))
                           (string (last-char to-encode)) ""))
             (to-encode (if (string=? trailing "") to-encode (drop-last to-encode)))
             (chrome 12))
        (let loop ((to-encode to-encode) (new-last-ew (or last-ew (string-length (last-line b)))))
          (if (string=? to-encode "")
              (begin (set-last! b (string-append (last-line b) trailing))
                     (and combine? new-last-ew))
              (let* ((remaining (- maxlen (string-length (last-line b))))
                     (text-space (- remaining chrome)))
                (if (<= text-space 0)
                    (let ((nl (steal-wsp! b)))
                      (add-line! b (if (string=? nl "") " " nl))
                      (loop to-encode (string-length (last-line b))))
                    (let shrink ((word (substring to-encode 0 (min text-space (string-length to-encode)))))
                      (let ((ew (ew-encode word)))
                        (if (and (> (string-length ew) remaining) (> (string-length word) 0))
                            (shrink (drop-last word))
                            (let ((rest (substring to-encode (string-length word) (string-length to-encode))))
                              (set-last! b (string-append (last-line b) ew))
                              (if (string=? rest "")
                                  (loop rest new-last-ew)
                                  (begin (add-line! b " ") (loop rest 1)))))))))))))

    (define (quoted-pairs s) (string-replace (string-replace s "\\" "\\\\") "\"" "\\\""))

    (define (refold-without-ew! parts b)
      (let loop ((parts parts))
        (unless (null? parts)
          (let* ((part (car parts)) (parts (cdr parts)) (tstr (tok-str part)))
            (cond
              ((<= (string-length tstr) (- maxlen (string-length (last-line b))))
               (set-last! b (string-append (last-line b) tstr))
               (loop parts))
              ((and (tok-break? part) (<= (+ (string-length tstr) 1) maxlen)
                    (let ((nl (steal-wsp! b)))
                      (and (or (not (string=? nl "")) (startswith-fws? part))
                           (begin (add-line! b (string-append nl tstr)) #t))))
               (loop parts))
              ((not (terminal? part)) (loop (append (tok-children part) parts)))
              (else
               (let ((nl (steal-wsp! b)))
                 (if (or (not (string=? nl "")) (startswith-fws? part))
                     (add-line! b (string-append nl tstr))
                     (set-last! b (string-append (last-line b) tstr))))
               (loop parts)))))))

    (define end-blocked (term "wrap_as_ew_blocked" ""))

    (define (refold-with-ew! parts b)
      (let loop ((parts parts) (last-ew #f) (last-word-is-ew #f) (blocked 0) (want #f))
        (unless (null? parts)
          (let ((part (car parts)) (parts (cdr parts)))
            (if (eq? part end-blocked)
                (loop parts last-ew last-word-is-ew (- blocked 1) want)
                (let* ((tstr (tok-str part))
                       (want (or want
                                 (if (or (string=? (tok-type part) "ptext") (contains-type? part "vtext"))
                                     (has-any? tstr specials-nl)
                                     (has-any? tstr "\r\n"))))
                       (ascii (ascii-string? tstr))
                       (want (or want (not ascii))))
                  (define (plain last-ew w)
                    ;; the part is written as it is
                    (cond
                      ((<= (string-length tstr) (- maxlen (string-length (last-line b))))
                       (set-last! b (string-append (last-line b) tstr))
                       (loop parts last-ew (and last-word-is-ew (string=? (strip-wsp tstr) "")) blocked w))
                      ((and (tok-break? part) (<= (+ (string-length tstr) 1) maxlen)
                            (let ((nl (steal-wsp! b)))
                              (and (or (not (string=? nl "")) (startswith-fws? part))
                                   (begin (add-line! b (string-append nl tstr)) #t))))
                       (loop parts #f (and last-word-is-ew (string=? (strip-wsp (last-line b)) "")) blocked w))
                      ((not (terminal? part))
                       (cond
                         ((string=? (tok-type part) "bare-quoted-string")
                          (refold-without-ew!
                            (append (list (term "ptext" "\""))
                                    (map (lambda (p) (term "ptext" (quoted-pairs (tok-str p)))) (tok-children part))
                                    (list (term "ptext" "\"")))
                            b)
                          (loop parts last-ew last-word-is-ew blocked w))
                         ((not (tok-ew? part))
                          (loop (append (tok-children part) (list end-blocked) parts) last-ew last-word-is-ew (+ blocked 1) w))
                         (else (loop (append (tok-children part) parts) last-ew last-word-is-ew blocked w))))
                      ((and (tok-ew? part) (= blocked 0))
                       (loop (cons part parts) last-ew last-word-is-ew blocked #t))
                      (else
                       (let ((nl (steal-wsp! b)))
                         (if (or (not (string=? nl "")) (startswith-fws? part))
                             (add-line! b (string-append nl tstr))
                             (set-last! b (string-append (last-line b) tstr))))
                       (loop parts last-ew (and last-word-is-ew (string=? (strip-wsp tstr) "")) blocked w))))
                  (if (and want (= blocked 0))
                      (cond
                        ((and (not (terminal? part)) (any (lambda (x) (not (tok-ew? x))) (tok-children part)))
                         (let ((encoded (and (tok-break? part)
                                             (let ((f (refold-tree part)))
                                               (substring f 0 (- (string-length f) 1))))))
                           (if (and encoded (not (string-contains? encoded "\n")))
                               (begin
                                 (when (> (string-length encoded) (- maxlen (string-length (last-line b))))
                                   (add-line! b (steal-wsp! b)))
                                 (set-last! b (string-append (last-line b) encoded))
                                 (loop parts #f #f blocked #f))
                               (loop (append (tok-children part) parts) #f last-word-is-ew blocked #f))))
                        ((not (terminal? part)) (loop (append (tok-children part) parts) last-ew last-word-is-ew blocked #f))
                        ((tok-ew? part)
                         (let ((new-ew (fold-as-ew! tstr b last-ew (tok-combine? part) last-word-is-ew)))
                           (loop parts new-ew #t blocked #f)))
                        (else (plain #f #f)))
                      (plain last-ew want))))))))

    ;; _refold_parse_tree -> the folded text, "\n" line ends.
    (define (refold-tree tree)
      (let ((b (lines-new)))
        (if (tok-ew? tree) (refold-with-ew! (tok-children tree) b) (refold-without-ew! (tok-children tree) b))
        (string-append (string-join (lines->list b) "\n") "\n")))

    (define (fold-header name tree)
      (refold-tree
        (tlist "header"
               (append (list (tlist "header-label" (list (term "header-name" name) (term "header-sep" ":"))))
                       (if (string=? (tok-str tree) "") '() (list (tlist "cfws" (list (term "fws" " ")))))
                       (list tree)))))

    ;; get_unstructured of a str: utext words and runs of white space.
    (define (unstructured-tree value)
      (let loop ((s value) (out '()))
        (if (string=? s "")
            (tlist "unstructured" (reverse out))
            (let* ((ws? (memv (string-ref s 0) wsp-chars))
                   (m (regexp-search (regexp (if ws? "^[ \t][\\s\x1c;-\x1f;]*" "^[^ \t]+")) s))
                   (tok (car m)))
              (loop (substring s (string-length tok) (string-length s))
                    (cons (term (if ws? "fws" "utext") tok) out))))))

    (define (unstructured-header-folded name value) (fold-header name (unstructured-tree value)))

    (define (dot-atom-text s)
      (let loop ((pieces (string-split s ".")) (out '()) (first #t))
        (if (null? pieces)
            (tlist "dot-atom-text" (reverse out))
            (loop (cdr pieces)
                  (let ((out (if first out (cons (term "dot" ".") out))))
                    (if (string=? (car pieces) "") out (cons (term "atext" (car pieces)) out)))
                  #f))))

    (define (cfws-space) (tlist "cfws" (list (term "fws" " "))))

    (define (addr-spec-tree addr lead)
      (let* ((i (last-index-of addr #\@))
             (local (substring addr 0 i))
             (domain (substring addr (+ i 1) (string-length addr))))
        (tlist "addr-spec"
               (list (tlist "local-part" (list (tlist "dot-atom" (append (if lead (list (cfws-space)) '())
                                                                         (list (dot-atom-text local)))))
                            #f)
                     (term "address-at-symbol" "@")
                     (tlist "domain" (list (tlist "dot-atom" (list (dot-atom-text domain)))) #f))
               #f)))

    ;; One address of ours: ("Name" . addr) or ("" . addr); lead: preceded by ", ".
    (define (address-tree a lead)
      (let ((name (car a)) (addr (cdr a)))
        (if (string=? name "")
            (tlist "address" (list (tlist "mailbox" (list (addr-spec-tree addr lead)))))
            (let* ((words (let loop ((s name) (out '()))
                            (if (string=? s "")
                                (reverse out)
                                (let* ((ws? (memv (string-ref s 0) wsp-chars))
                                       (tok (car (regexp-search (regexp (if ws? "^[ \t][\\s\x1c;-\x1f;]*" "^[^ \t]+")) s))))
                                  (loop (substring s (string-length tok) (string-length s))
                                        (cons (term (if ws? "fws" "ptext") tok) out))))))
                   (bare (vector 'L "bare-quoted-string" (string-append "\"" (quoted-pairs name) "\"") words #t #t #t))
                   (qs (tlist "quoted-string" (append (if lead (list (cfws-space)) '()) (list bare (cfws-space)))))
                   (display (tlist "display-name" (list qs) #t #f))
                   (angle (tlist "angle-addr" (list (term "angle-addr-start" "<") (addr-spec-tree addr #f)
                                                    (term "angle-addr-end" ">"))
                                 #f)))
              (tlist "address" (list (tlist "mailbox" (list (tlist "name-addr" (list display angle))))))))))

    (define (address-list-tree addresses)
      (tlist "address-list"
             (let loop ((as addresses) (first #t) (out '()))
               (if (null? as)
                   (reverse out)
                   (loop (cdr as) #f
                         (cons (address-tree (car as) (not first))
                               (if first out (cons (term "list-separator" "," #f #f) out))))))))

    (define (address-header-folded name addresses) (fold-header name (address-list-tree addresses)))

    ;; "<a@b>" -> a msg-id token (trailing CFWS when another id follows in a list)
    (define (msg-id-tree id more)
      (let* ((inner (substring id 1 (- (string-length id) 1)))
             (i (string-index-of inner "@")))
        (tlist "msg-id"
               (append (list (term "msg-id-start" "<"))
                       (if i
                           (list (dot-atom-text (substring inner 0 i)) (term "address-at-symbol" "@")
                                 (dot-atom-text (substring inner (+ i 1) (string-length inner))))
                           (list (dot-atom-text inner)))
                       (list (term "msg-id-end" ">"))
                       (if more (list (cfws-space)) '()))
               #f)))

    ;; Message-ID (one id) or In-Reply-To / References (a list of ids, separated by single spaces)
    (define (msgid-header-folded name ids)
      (fold-header name
                   (if (string=? (string-downcase name) "message-id")
                       (tlist "message-id" (list (msg-id-tree (car ids) #f)) #f)
                       (tlist "message-id-list"
                              (let loop ((ids ids) (out '()))
                                (if (null? ids)
                                    (reverse out)
                                    (loop (cdr ids) (cons (msg-id-tree (car ids) (pair? (cdr ids))) out))))))))

    (define (address-display addresses)
      (string-join (map (lambda (a)
                          (cond ((string=? (car a) "") (cdr a))
                                ((has-specials? (car a)) (string-append (quote-string (car a)) " <" (cdr a) ">"))
                                (else (string-append (car a) " <" (cdr a) ">"))))
                        addresses)
                   ", "))

    ;; contentmanager._encode_text(text, "utf-8", None, policy.default) -> (values cte payload)
    (define (text-part-encode text)
      (let* ((lines (map (lambda (l) (string->utf8 l)) (split-lines text)))
             (lens (map bytevector-length lines))
             (normal (string-append (string-join (map utf8-decode lines) "\n") "\n")))
        (if (<= (apply max 0 lens) maxlen)
            (values (if (ascii-string? normal) "7bit" "8bit") normal)
            (let* ((first10 (take lines (min 10 (length lines))))
                   (sniff (apply bytevector-append (map (lambda (l) (bytevector-append l (bytevector 10))) first10)))
                   (sniff-qp (qp-encode-body (bytes->latin1 sniff) maxlen))
                   (sniff-b64-len (+ (* 4 (quotient (+ (bytevector-length sniff) 2) 3)) 1)))
              (if (> (string-length sniff-qp) sniff-b64-len)
                  (values "base64" (wrap-b64 (base64-encode-bytes (apply bytevector-append (map (lambda (l) (bytevector-append l (bytevector 10))) lines)))))
                  (if (<= (length lines) 10)
                      (values "quoted-printable" sniff-qp)
                      (values "quoted-printable"
                              (qp-encode-body (bytes->latin1 (string->utf8 normal)) maxlen))))))))

    ;; binascii.b2a_base64(data, wrapcol=78): lines of 76 characters (whole groups of 4)
    (define (wrap-b64 s)
      (let ((width (* 4 (quotient maxlen 4))))
        (let loop ((i 0) (out '()))
          (if (>= i (string-length s))
              (string-append (string-join (reverse out) "\n") "\n")
              (loop (+ i width) (cons (substring s i (min (string-length s) (+ i width))) out))))))

    (define (random-integer-below n)
      (let* ((bv (secure-random-bytes 16))
             (big (let loop ((i 0) (acc 0)) (if (= i 16) acc (loop (+ i 1) (+ (* acc 256) (bytevector-u8-ref bv i)))))))
        (modulo big n)))

    (define maxsize 9223372036854775807)

    (define (make-boundary)
      (string-append "===============" (string-pad (number->string (random-integer-below maxsize)) 19 "0") "=="))

    ;; The multipart/alternative body as email.generator writes it (policy.default, "\n").
    ;; (alternative-message headers plain html) writes the html part with its own MIME-Version line, as
    ;; add_alternative does; the list form writes none in the parts.
    (define (alternative-message header-lines . rest)
      (let ((parts (cond ((and (= (length rest) 1) (list? (car rest)) (pair? (car rest)))
                          (map (lambda (p) (alternative-part (car p) (cdr p) #f)) (car rest)))
                         ((= (length rest) 2)
                          (list (alternative-part "plain" (car rest) #f) (alternative-part "html" (cadr rest) #t)))
                         (else (error "alternative-message: (headers plain html) or (headers ((subtype . text) ...))"
                                      rest)))))
        (let ((boundary (let try ((b (make-boundary)) (counter 0) (base #f))
                          (let ((rx (regexp (string-append "(?m)^--" (regexp-quote b) "(--)?$"))))
                            (if (any-part? (lambda (part) (regexp-search rx part)) parts)
                                (try (string-append (or base b) "." (number->string counter)) (+ counter 1) (or base b))
                                b)))))
          (string-append header-lines
                         "MIME-Version: 1.0\nContent-Type: multipart/alternative;\n boundary=\"" boundary "\"\n\n"
                         (apply string-append (map (lambda (part) (string-append "--" boundary "\n" part "\n")) parts))
                         "--" boundary "--\n"))))

    (define (alternative-part subtype text mime-version?)
      (let-values (((cte payload) (text-part-encode text)))
        (string-append "Content-Type: text/" subtype "; charset=\"utf-8\"\nContent-Transfer-Encoding: " cte
                       (if mime-version? "\nMIME-Version: 1.0" "") "\n\n" payload)))

    (define (any-part? pred parts)
      (and (pair? parts) (or (pred (car parts)) (any-part? pred (cdr parts)))))

    (define (mail-date . seconds)
      (time->string (if (pair? seconds) (car seconds) (exact (floor (current-time)))) "%a, %d %b %Y %H:%M:%S %z" "local"))

    (define (make-message-id domain)
      (string-append "<" (number->string (exact (floor (* 100 (current-time))))) "."
                     (number->string (+ 1000 (random-integer-below 98000))) "."
                     (number->string (random-integer-below 18446744073709551616)) "@" domain ">"))))
