;; ===========================================================================
;; (creme mail): mail addresses as they appear in From:, To: and Cc:
;; headers, read the way Python's email.utils reads them.
;;
;;   (parse-address "Anna Weber <anna@x.de>")    -> ("Anna Weber" . "anna@x.de")
;;       one address: (name . address), "" for a part that is not there;
;;       ("" . "") for an empty header or one with several addresses.
;;       "anna@x.de (Anna Weber)" names her too; a quoted name keeps its
;;       comma ("\"Weber, Anna\" <anna@x.de>").
;;   (parse-addresses (list to-header cc-header ...))
;;       every address in these headers, as (name . address) pairs, in
;;       order; an empty header gives ("" . ""), a group ("team: a@x, b@y;")
;;       its members.
;;
;; Encoded names (=?utf-8?q?...?=) are kept as they are, as Python's
;; parseaddr keeps them.
;;
;;   (parse-address-strict header)
;;   (parse-addresses-strict (list header ...))
;;       Python's email.utils.parseaddr and getaddresses (strict, the
;;       default since 3.13) step by step: its RFC 2822 parser
;;       (_parseaddr.AddrlistClass: comments, quoted strings, routes, domain
;;       literals, groups) and the checks strict mode adds (unbalanced
;;       parentheses, a "[" left in an address, and for getaddresses as many
;;       addresses as commas say, else (("" . ""))). The headers are joined
;;       with ", "; one that is no string counts as "". parse-address and
;;       parse-addresses above are an older, looser reading.
;;
;; Reading a mail's text and kind:
;;
;;   (strip-quoted-reply text ['signature #t] ['inline #t])
;;       the part of a reply its sender wrote: cut at the first quote marker
;;       ("On ... wrote:", "Am ... schrieb ...:", "-----Original Message-----"
;;       and the German and forwarded forms, a From:/Von: line followed by
;;       Sent:/Date:/To: or their German names, a line of 8 or more "_"),
;;       every line quoted with ">" dropped, trailing blank lines and spaces
;;       removed. A "-- " signature is cut too unless 'signature #t; 'inline
;;       #t keeps the ">" lines that come before text of the sender's own
;;       (an inline reply) and drops only the trailing ones. The text itself
;;       when nothing is quoted.
;;   (automated-mail-signs headers ['from address] ['subject text]
;;                         ['calendar-part #t])
;;       what shows that no person wrote this mail to the reader, as a list
;;       in this order: auto-reply (Auto-Submitted: auto-replied,
;;       X-Autoreply, X-Autorespond, an out-of-office subject in English or
;;       German), calendar (an invitation or reply subject, a text/calendar
;;       part, calendar-notification@), github (X-GitHub-Reason, github.com),
;;       jira (X-JIRA-Fingerprint), confluence (an X-Confluence-* header),
;;       list (List-Id, List-Unsubscribe, Precedence: list), bulk (Precedence:
;;       bulk or junk), automated (any other Auto-Submitted but "no", or a
;;       no-reply, do-not-reply (with "-", "_" or nothing between),
;;       mailer-daemon (likewise), postmaster or bounce
;;       sender). headers: an alist, names as strings or symbols in any case.
;;   (automated-mail-kind headers ...) -> the first of those signs, or #f.
;; ===========================================================================

(define-library (creme mail)
  (import (scheme base) (scheme char) (creme string) (creme regex))
  (export parse-address parse-addresses parse-address-strict parse-addresses-strict
          strip-quoted-reply automated-mail-signs automated-mail-kind)
  (begin
    ;; Splits at the commas outside "quotes", <angle brackets> and (comments).
    (define (split-addresses s)
      (let loop ((cs (string->list s)) (current '()) (items '()) (quote? #f) (angle 0) (paren 0))
        (cond ((null? cs) (reverse (cons (list->string (reverse current)) items)))
              ((and quote? (char=? (car cs) #\\) (pair? (cdr cs)))
               (loop (cddr cs) (cons (cadr cs) (cons #\\ current)) items quote? angle paren))
              ((char=? (car cs) #\")
               (loop (cdr cs) (cons (car cs) current) items (not quote?) angle paren))
              (quote? (loop (cdr cs) (cons (car cs) current) items quote? angle paren))
              ((char=? (car cs) #\<) (loop (cdr cs) (cons (car cs) current) items quote? (+ angle 1) paren))
              ((char=? (car cs) #\>) (loop (cdr cs) (cons (car cs) current) items quote? (max 0 (- angle 1)) paren))
              ((char=? (car cs) #\() (loop (cdr cs) (cons (car cs) current) items quote? angle (+ paren 1)))
              ((char=? (car cs) #\)) (loop (cdr cs) (cons (car cs) current) items quote? angle (max 0 (- paren 1))))
              ((and (char=? (car cs) #\,) (= angle 0) (= paren 0))
               (loop (cdr cs) '() (cons (list->string (reverse current)) items) quote? angle paren))
              (else (loop (cdr cs) (cons (car cs) current) items quote? angle paren)))))

    (define (index-of s ch)
      (let loop ((i 0))
        (cond ((= i (string-length s)) #f)
              ((char=? (string-ref s i) ch) i)
              (else (loop (+ i 1))))))

    ;; The first `ch` outside "quotes".
    (define (index-outside-quotes s ch)
      (let loop ((i 0) (quote? #f))
        (cond ((= i (string-length s)) #f)
              ((and quote? (char=? (string-ref s i) #\\)) (loop (+ i 2) quote?))
              ((char=? (string-ref s i) #\") (loop (+ i 1) (not quote?)))
              ((and (not quote?) (char=? (string-ref s i) ch)) i)
              (else (loop (+ i 1) quote?)))))

    (define (collapse-spaces s)
      (string-join (filter-words (string-split (string-trim s) " ")) " "))

    (define (filter-words ws)
      (cond ((null? ws) '())
            ((string=? (car ws) "") (filter-words (cdr ws)))
            (else (cons (car ws) (filter-words (cdr ws))))))

    (define (without-spaces s)
      (list->string (let loop ((cs (string->list s)))
                      (cond ((null? cs) '())
                            ((char-whitespace? (car cs)) (loop (cdr cs)))
                            (else (cons (car cs) (loop (cdr cs))))))))

    ;; "\"Weber, Anna\"" -> Weber, Anna
    (define (unquote-name s)
      (let ((t (string-trim s)))
        (if (and (>= (string-length t) 2) (char=? (string-ref t 0) #\")
                 (char=? (string-ref t (- (string-length t) 1)) #\"))
            (let loop ((cs (string->list (substring t 1 (- (string-length t) 1)))) (out '()))
              (cond ((null? cs) (list->string (reverse out)))
                    ((and (char=? (car cs) #\\) (pair? (cdr cs))) (loop (cddr cs) (cons (cadr cs) out)))
                    (else (loop (cdr cs) (cons (car cs) out)))))
            (collapse-spaces t))))

    (define (first-word s)
      (let ((words (filter-words (string-split (string-trim s) " "))))
        (if (null? words) "" (car words))))

    ;; One address: (name . address).
    (define (parse-one item)
      (let ((t (string-trim item)))
        (cond ((string=? t "") (cons "" ""))
              ((index-of t #\<)
               => (lambda (lt)
                    (let* ((gt (or (index-of t #\>) (string-length t)))
                           (addr (without-spaces (substring t (+ lt 1) (max (+ lt 1) gt))))
                           (name (unquote-name (substring t 0 lt))))
                      (cons name addr))))
              ((index-outside-quotes t #\()
               => (lambda (open)
                    (let* ((close (or (index-of t #\)) (string-length t)))
                           (comment (collapse-spaces (substring t (+ open 1) (max (+ open 1) close))))
                           (rest (string-append (substring t 0 open)
                                                (if (< close (string-length t)) (substring t (+ close 1) (string-length t)) ""))))
                      (cons comment (first-word rest)))))
              (else (cons "" (first-word t))))))

    ;; A group, "name: a@x, b@y;", is its members; "name:;" is none.
    (define (group-members item)
      (let ((colon (index-outside-quotes item #\:)))
        (if (and colon (not (index-of (substring item 0 colon) #\<)) (not (index-of (substring item 0 colon) #\@)))
            (let* ((rest (substring item (+ colon 1) (string-length item)))
                   (semi (index-outside-quotes rest #\;)))
              (list (if semi (substring rest 0 semi) rest)))
            #f)))

    (define (items-of header)
      (let loop ((items (split-addresses header)) (out '()))
        (cond ((null? items) (reverse out))
              ((group-members (car items))
               => (lambda (members) (loop (append members (cdr items)) out)))
              (else (loop (cdr items) (cons (car items) out))))))

    (define (parse-addresses headers)
      (let ((items (items-of (string-join (map (lambda (h) (if (string? h) h "")) headers) ", "))))
        (let loop ((items items) (out '()))
          (cond ((null? items) (reverse out))
                (else
                 (let ((p (parse-one (car items))))
                   (if (and (string=? (car p) "") (string=? (cdr p) "") (pair? out))
                       (loop (cdr items) out)
                       (loop (cdr items) (cons p out)))))))))

    (define (parse-address header)
      (let ((items (filter-words (map string-trim (items-of (if (string? header) header ""))))))
        (if (= (length items) 1) (parse-one (car items)) (cons "" ""))))

    ;; ------------------------------------------------------------------ strict addresses

    ;; str.isspace()
    (define (py-space? c)
      (let ((n (char->integer c)))
        (or (<= 9 n 13) (<= #x1c n #x20) (= n #x85) (= n #xa0) (= n #x1680) (<= #x2000 n #x200a)
            (= n #x2028) (= n #x2029) (= n #x202f) (= n #x205f) (= n #x3000))))

    (define addr-specials (string->list "()<>@,:;.\"[]"))
    (define addr-lws (list #\space #\tab))
    (define addr-fws (list #\space #\tab #\return #\newline))
    (define addr-atomends (append addr-specials addr-fws))
    (define addr-phraseends (let loop ((cs addr-atomends)) (cond ((null? cs) '()) ((char=? (car cs) #\.) (loop (cdr cs))) (else (cons (car cs) (loop (cdr cs)))))))

    (define (py-space-only? s) (let loop ((cs (string->list s))) (or (null? cs) (and (py-space? (car cs)) (loop (cdr cs))))))

    ;; _AddressList(field).addresslist: (name . address) pairs
    (define (address-list field)
      (let ((v (list->vector (string->list field)))
            (pos 0)
            (comments '()))                 ; newest first
        (define n (vector-length v))
        (define (at) (vector-ref v pos))
        (define (more?) (< pos n))
        (define (comment-text) (string-join (reverse comments) " "))
        (define (gotonext)
          (let loop ((ws '()))
            (cond ((and (more?) (memv (at) addr-fws))
                   (let ((c (at))) (set! pos (+ pos 1)) (loop (if (memv c addr-lws) (cons c ws) ws))))
                  ((and (more?) (char=? (at) #\())
                   (set! comments (cons (getcomment) comments)) (loop ws))
                  (else (list->string (reverse ws))))))
        (define (getdelimited opener ends comments?)
          (if (not (char=? (at) opener))
              ""
              (begin
                (set! pos (+ pos 1))
                (let loop ((out '()) (quote? #f))
                  (cond ((not (more?)) (apply string-append (reverse out)))
                        (quote? (let ((c (at))) (set! pos (+ pos 1)) (loop (cons (string c) out) #f)))
                        ((memv (at) ends) (set! pos (+ pos 1)) (apply string-append (reverse out)))
                        ((and comments? (char=? (at) #\()) (let ((c (getcomment))) (loop (cons c out) #f)))
                        ((char=? (at) #\\) (set! pos (+ pos 1)) (loop out #t))
                        (else (let ((c (at))) (set! pos (+ pos 1)) (loop (cons (string c) out) #f))))))))
        (define (getquote) (getdelimited #\" (list #\" #\return) #f))
        (define (getcomment) (getdelimited #\( (list #\) #\return) #t))
        (define (getdomainliteral) (string-append "[" (getdelimited #\[ (list #\] #\return) #f) "]"))
        (define (getatom ends)
          (let loop ((out '()))
            (if (and (more?) (not (memv (at) ends)))
                (let ((c (at))) (set! pos (+ pos 1)) (loop (cons c out)))
                (list->string (reverse out)))))
        (define (getphraselist)
          (let loop ((out '()))
            (cond ((not (more?)) (reverse out))
                  ((memv (at) addr-fws) (set! pos (+ pos 1)) (loop out))
                  ((char=? (at) #\") (let ((q (getquote))) (loop (cons q out))))
                  ((char=? (at) #\() (set! comments (cons (getcomment) comments)) (loop out))
                  ((memv (at) addr-phraseends) (reverse out))
                  (else (let ((a (getatom addr-phraseends))) (loop (cons a out)))))))
        (define (getdomain)
          (let loop ((out '()))
            (cond ((not (more?)) (apply string-append (reverse out)))
                  ((memv (at) addr-lws) (set! pos (+ pos 1)) (loop out))
                  ((char=? (at) #\() (set! comments (cons (getcomment) comments)) (loop out))
                  ((char=? (at) #\[) (let ((d (getdomainliteral))) (loop (cons d out))))
                  ((char=? (at) #\.) (set! pos (+ pos 1)) (loop (cons "." out)))
                  ((char=? (at) #\@) "")
                  ((memv (at) addr-atomends) (apply string-append (reverse out)))
                  (else (let ((a (getatom addr-atomends))) (loop (cons a out)))))))
        (define (getaddrspec)
          (gotonext)
          (let loop ((out '()))
            (define (drop-ws xs) (if (and (pair? xs) (py-space-only? (car xs))) (cdr xs) xs))
            (define (next out preserve?)
              (let ((ws (gotonext)))
                (loop (if (and preserve? (not (string=? ws ""))) (cons ws out) out))))
            (cond ((and (more?) (char=? (at) #\.))
                   (let ((out (cons "." (drop-ws out)))) (set! pos (+ pos 1)) (next out #f)))
                  ((and (more?) (char=? (at) #\"))
                   (let ((q (getquote))) (next (cons (string-append "\"" (quote-pairs q) "\"") out) #t)))
                  ((and (more?) (memv (at) addr-atomends)) (finish-addrspec (drop-ws out)))
                  ((more?) (let ((a (getatom addr-atomends))) (next (cons a out) #t)))
                  (else (finish-addrspec out)))))
        (define (finish-addrspec out)
          (let ((local (apply string-append (reverse out))))
            (if (or (not (more?)) (not (char=? (at) #\@)))
                local
                (begin
                  (set! pos (+ pos 1))
                  (gotonext)
                  (let ((domain (getdomain)))
                    (if (string=? domain "") "" (string-append local "@" domain)))))))
        (define (getrouteaddr)
          (set! pos (+ pos 1))
          (gotonext)
          (let loop ((route? #f) (addr ""))
            (cond ((not (more?)) addr)
                  (route? (getdomain) (gotonext) (loop #f addr))
                  ((char=? (at) #\>) (set! pos (+ pos 1)) addr)
                  ((char=? (at) #\@) (set! pos (+ pos 1)) (gotonext) (loop #t addr))
                  ((char=? (at) #\:) (set! pos (+ pos 1)) (gotonext) (loop #f addr))
                  (else (let ((a (getaddrspec))) (set! pos (+ pos 1)) a)))))
        (define (getaddress)
          (set! comments '())
          (gotonext)
          (let* ((oldpos pos)
                 (plist (getphraselist)))
            (gotonext)
            (let ((result
                   (cond ((not (more?)) (if (pair? plist) (list (cons (comment-text) (car plist))) '()))
                         ((memv (at) (list #\. #\@))
                          (set! pos oldpos)
                          (let ((spec (getaddrspec))) (list (cons (comment-text) spec))))
                         ((char=? (at) #\:)
                          (set! pos (+ pos 1))
                          (let loop ((out '()))
                            (if (not (more?))
                                out
                                (begin
                                  (gotonext)
                                  (if (and (more?) (char=? (at) #\;))
                                      (begin (set! pos (+ pos 1)) out)
                                      (loop (append out (getaddress))))))))
                         ((char=? (at) #\<)
                          (let ((route (getrouteaddr)))
                            (list (cons (if (pair? comments)
                                            (string-append (string-join plist " ") " (" (comment-text) ")")
                                            (string-join plist " "))
                                        route))))
                         ((pair? plist) (list (cons (comment-text) (car plist))))
                         (else (when (memv (at) addr-specials) (set! pos (+ pos 1))) '()))))
              (gotonext)
              (when (and (more?) (char=? (at) #\,)) (set! pos (+ pos 1)))
              result)))
        (if (string=? field "")
            '()
            (let loop ((out '()))
              (if (not (more?))
                  (reverse out)
                  (let ((ad (getaddress)))
                    (loop (if (pair? ad) (append (reverse ad) out) (cons (cons "" "") out)))))))))

    ;; quote(): backslashes and double quotes as quoted pairs
    (define (quote-pairs s)
      (apply string-append (map (lambda (c) (cond ((char=? c #\\) "\\\\") ((char=? c #\") "\\\"") (else (string c))))
                                (string->list s))))

    ;; _iter_escaped_chars: the characters, a backslash and what follows it as one ("\\x")
    (define (escaped-chars s)
      (let loop ((cs (string->list s)) (out '()))
        (cond ((null? cs) (reverse out))
              ((char=? (car cs) #\\)
               (if (null? (cdr cs)) (reverse (cons "\\" out)) (loop (cddr cs) (cons (string #\\ (cadr cs)) out))))
              (else (loop (cdr cs) (cons (string (car cs)) out))))))

    ;; _strip_quoted_realnames: the "quoted" parts taken out
    (define (strip-quoted-names s)
      (if (not (memv #\" (string->list s)))
          s
          (let loop ((cs (string->list s)) (i 0) (start 0) (open #f) (out '()))
            (cond ((null? cs)
                   (apply string-append (reverse (if (< start (string-length s)) (cons (substring s start (string-length s)) out) out))))
                  ((and (char=? (car cs) #\\) (pair? (cdr cs))) (loop (cddr cs) (+ i 2) start open out))
                  ((char=? (car cs) #\")
                   (if (not open)
                       (loop (cdr cs) (+ i 1) start i out)
                       (loop (cdr cs) (+ i 1) (+ i 1) #f (if (= start open) out (cons (substring s start open) out)))))
                  (else (loop (cdr cs) (+ i 1) start open out))))))

    ;; _check_parenthesis
    (define (balanced-parens? s)
      (let loop ((cs (escaped-chars (strip-quoted-names s))) (opens 0))
        (cond ((null? cs) (= opens 0))
              ((string=? (car cs) "(") (loop (cdr cs) (+ opens 1)))
              ((string=? (car cs) ")") (and (> opens 0) (loop (cdr cs) (- opens 1))))
              (else (loop (cdr cs) opens)))))

    (define (pre-parse s) (if (balanced-parens? s) s "('', '')"))
    (define (post-parse pairs)
      (map (lambda (p) (if (memv #\[ (string->list (cdr p))) (cons "" "") p)) pairs))

    (define (parse-addresses-strict headers)
      (let* ((values (map (lambda (h) (pre-parse (if (string? h) h ""))) headers))
             (result (post-parse (address-list (string-join values ", "))))
             (expected (apply + (map (lambda (v) (+ 1 (length (filter-char #\, (string->list (strip-quoted-names v)))))) values))))
        (if (= (length result) expected) result (list (cons "" "")))))

    (define (filter-char c cs) (cond ((null? cs) '()) ((char=? (car cs) c) (cons c (filter-char c (cdr cs)))) (else (filter-char c (cdr cs)))))

    (define (parse-address-strict header)
      (if (not (string? header))
          (cons "" "")
          (let ((pairs (post-parse (address-list (pre-parse header)))))
            (if (= (length pairs) 1) (car pairs) (cons "" "")))))

    ;; ---- the sender's own text of a reply ----------------------------------

    (define quote-marker
      (regexp
       (string-append
        "(?mi)^(?:(?:On\\s[^\\n]{3,200}?(?:\\n[^\\n]{0,200}?)?\\s?wrote:"
        "|Am\\s[^\\n]{3,200}?(?:\\n[^\\n]{0,200}?)?\\s?schrieb[^\\n]{0,200}?(?:\\n[^\\n]{0,200}?)?:"
        "|_{8,})[ \\t]*$"
        "|-{2,}\\s*(?:Original Message|Ursprüngliche Nachricht|Forwarded message|Weitergeleitete Nachricht)\\s*-{2,}"
        "|(?:From|Von):\\s[^\\n]+\\n(?:Sent|Gesendet|Date|Datum|To|An):\\s)")))
    (define signature-marker (regexp "(?m)^--[ \\t]?$"))

    (define (option-value opts key default)
      (let loop ((o opts))
        (cond ((or (null? o) (null? (cdr o))) default)
              ((eq? (car o) key) (cadr o))
              (else (loop (cddr o))))))

    (define (cut-at re text)
      (let ((m (regexp-match-positions re text))) (if m (substring text 0 (caar m)) text)))

    (define (quoted-line? line) (string-prefix? (string-trim line) ">"))
    (define (blank-line? line) (string=? (string-trim line) ""))

    (define (strip-quoted-reply text . opts)
      (let* ((text (cut-at quote-marker text))
             (text (if (option-value opts 'signature #f) text (cut-at signature-marker text)))
             (lines (string-lines text))
             (lines (if (option-value opts 'inline #f)
                        (reverse (let drop ((ls (reverse lines)))
                                   (if (and (pair? ls) (or (quoted-line? (car ls)) (blank-line? (car ls))))
                                       (drop (cdr ls))
                                       ls)))
                        (let keep ((ls lines) (out '()))
                          (cond ((null? ls) (reverse out))
                                ((quoted-line? (car ls)) (keep (cdr ls) out))
                                (else (keep (cdr ls) (cons (car ls) out))))))))
        ;; no trailing spaces on a line, no blank lines at the end
        (let trim ((ls (reverse (map (lambda (l) (string-trim-right-spaces l)) lines))))
          (if (and (pair? ls) (string=? (car ls) ""))
              (trim (cdr ls))
              (string-join (reverse ls) "\n")))))

    (define (string-trim-right-spaces s)
      (let loop ((k (string-length s)))
        (if (and (> k 0) (char-whitespace? (string-ref s (- k 1)))) (loop (- k 1)) (substring s 0 k))))

    ;; ---- automated mail -----------------------------------------------------

    (define autoreply-subject
      (regexp (string-append "(?i)\\A\\s*(?:Automatic reply|Auto[- ]?reply|Autoreply|Out of (?:the )?office|"
                             "Abwesend|Automatische Antwort|Abwesenheitsnotiz)\\b")))
    (define calendar-subject
      (regexp (string-append
               "(?i)\\A\\s*(?:Invitation|Updated invitation|Invitation with note updated|New event|Accepted|Declined|"
               "Tentatively accepted|Canceled event|Cancelled event|Event canceled|Einladung|Aktualisierte Einladung|"
               "Einladung mit Hinweis aktualisiert|Neuer Termin|Angenommen|Abgelehnt|Mit Vorbehalt angenommen|"
               "Vorläufig angenommen|Abgesagter Termin|Termin abgesagt|Termin mit Hinweis abgesagt)\\b")))
    (define no-reply-local
      (regexp "(?i)(?:^|[._+-])(?:no[-_]?reply|do[-_]?not[-_]?reply|mailer[-_]?daemon|postmaster|bounces?)(?:$|[._+-])"))

    (define (header-name h) (string-downcase (if (symbol? h) (symbol->string h) h)))
    (define (header-value headers name)
      (let loop ((hs headers))
        (cond ((null? hs) #f)
              ((and (pair? (car hs)) (string=? (header-name (caar hs)) name))
               (let ((v (cdar hs))) (if (string? v) v "")))
              (else (loop (cdr hs))))))

    (define (automated-mail-signs headers . opts)
      (let* ((from (string-downcase (let ((f (option-value opts 'from ""))) (if (string? f) f ""))))
             (at (string-index-of from "@"))
             (local (if at (substring from 0 at) from))
             (domain (if at (substring from (+ at 1) (string-length from)) ""))
             (subject (let ((s (option-value opts 'subject ""))) (if (string? s) s "")))
             (auto (string-downcase (string-trim (or (header-value headers "auto-submitted") "no"))))
             (precedence (string-downcase (string-trim (or (header-value headers "precedence") ""))))
             (sign (lambda (name test) (if test (list name) '()))))
        (append
         (sign 'auto-reply (or (string-prefix? auto "auto-replied") (header-value headers "x-autoreply")
                               (header-value headers "x-autorespond") (regexp-matches? autoreply-subject subject)))
         (sign 'calendar (or (regexp-matches? calendar-subject subject) (option-value opts 'calendar-part #f)
                             (string=? local "calendar-notification")))
         (sign 'github (or (header-value headers "x-github-reason")
                           (string=? domain "github.com") (string-suffix? domain ".github.com")))
         (sign 'jira (header-value headers "x-jira-fingerprint"))
         (sign 'confluence (let loop ((hs headers))
                             (and (pair? hs)
                                  (or (and (pair? (car hs)) (string-prefix? (header-name (caar hs)) "x-confluence"))
                                      (loop (cdr hs))))))
         (sign 'list (or (header-value headers "list-id") (header-value headers "list-unsubscribe")
                         (string=? precedence "list")))
         (sign 'bulk (member precedence '("bulk" "junk")))
         (sign 'automated (or (not (or (member auto '("no" "")) (string-prefix? auto "auto-replied")))
                              (and (not (string=? local "")) (regexp-matches? no-reply-local local)))))))

    (define (automated-mail-kind headers . opts)
      (let ((signs (apply automated-mail-signs headers opts)))
        (and (pair? signs) (car signs))))))
