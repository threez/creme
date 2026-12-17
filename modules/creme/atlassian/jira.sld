;; ===========================================================================
;; (creme atlassian jira): Jira Server / Data Center's REST API v2 with a
;; personal access token, over (creme http)'s http-exchange: JSON both
;; ways, one table of what a failure means, and the calls a client of
;; issues and comments needs.
;;
;;   (make-jira url token ['timeout 30] ['user-agent "creme-jira/1"])
;;       a handle for the Jira at url (its base URL; redirects are not
;;       followed, so the token goes nowhere else)
;;   (jira-request jira method path ['query alist] ['body data]
;;                 ['headers alist] ['exact #t] ['write #t])
;;       one request: query encoded as RFC 3986 form data, body written as
;;       JSON; the answer as data ((creme data); 'exact keeps null and {}),
;;       #f for an empty answer. 'write marks a request that changes
;;       something: a timeout, a broken connection, a 504 or an answer that
;;       is no JSON is then unknown-outcome (it may have gone through).
;;   (jira-clock-offset jira)
;;       Jira's clock minus ours in microseconds, from the Date of its last
;;       successful answer (0 before one)
;;   (jira-error? e) (jira-error-kind e) (jira-error-status e)
;;   (jira-error-retry-after e)
;;       a failure (an error object, message "METHOD path: HTTP n (Jira's
;;       errorMessages and errors)") and its kind: auth (401, 403),
;;       rate-limited (429; retry-after: its Retry-After in seconds, kept
;;       between 5 and 3600, else 60), redirect (3xx), invalid (400),
;;       not-found (404), refused (another 4xx), server (5xx), timeout,
;;       unreachable, broken (the connection broke), parse (no JSON),
;;       unknown-outcome (see 'write); status #f when there was no answer
;;
;; Issues and comments:
;;   The reading calls take 'exact (null and {} kept, as jira-request's).
;;   (jira-myself jira)
;;   (jira-search jira jql ['start 0] ['max 50] ['fields "summary,..."]
;;                ['changelog #t])           one page: issues, total, ...
;;   (jira-search-all jira jql ['max 200] ['page 50] ['fields f]
;;                    ['changelog #t])       the issues of every page
;;   (jira-issue jira key ['fields f] ['changelog #t])
;;   (jira-comments jira key ['from n])     its comments from the nth,
;;                                           oldest first, page by page
;;   (jira-issue-comments jira issue)       all comments of an issue read
;;                                           with its comment field: those it
;;                                           holds, and the rest when Jira
;;                                           cut them short
;;   (jira-add-comment jira key body)       -> the comment
;;   (jira-transitions jira key)
;;   (jira-pick-transition transitions wanted)
;;                                           the transition named wanted, or
;;                                           leading to a status of that
;;                                           name (any case), else #f
;;   (jira-transition-for jira key wanted)  the same among the issue's
;;                                           transitions
;;   (jira-transition! jira key id)
;; People and mentions:
;;   (jira-user-search jira query ['max 5])
;;   (jira-issue-users jira key query ['max 8])
;;                                           who can see the issue, matching
;;   (jira-mention name)                     "[~name]"
;;   (jira-mentions text)                    the names a wiki text mentions
;;                                           ([~name], [~accountid:id]),
;;                                           once each: ((name . n)
;;                                           (account? . #t/#f))
;;   (jira-mentionable? name)                a name a mention can hold
;; Comment reactions (Data Center's internal API, as its issue page uses):
;;   (jira-reaction-emojis jira)             the emoji ids it takes, in its
;;                                           order ("1f44d" ...)
;;   (jira-comment-reactions jira comment-ids ['batch 10])
;;                                           its reactions to these comments
;;                                           (commentId, emojiId, count,
;;                                           users, reacted)
;;   (jira-react jira comment-id emoji-id)
;;   (jira-unreact jira comment-id emoji-id)
;;   (jira-emoji emoji-id)                   "1f44d" -> "👍" (":name:" for
;;                                           one that is no code points)
;;   (jira-emoji-id emoji)                   "👍" -> "1f44d"
;; Other:
;;   (jira-issue-key? s)                     "ABC-12"
;;   (jira-browse-url jira key)
;;
;; Opens network connections: not for sandboxed scripts (bin/creme only).
;; ===========================================================================
(define-library (creme atlassian jira)
  (export make-jira jira? jira-url jira-request jira-clock-offset
          jira-error? jira-error-kind jira-error-status jira-error-retry-after
          jira-myself jira-search jira-search-all jira-issue jira-comments jira-issue-comments jira-add-comment
          jira-transitions jira-pick-transition jira-transition-for jira-transition!
          jira-user-search jira-issue-users jira-mention jira-mentions jira-mentionable?
          jira-reaction-emojis jira-comment-reactions jira-react jira-unreact jira-emoji jira-emoji-id
          jira-issue-key? jira-browse-url)
  (import (scheme base) (scheme char) (scheme cxr) (only (scheme inexact) finite?)
          (creme data) (creme string) (creme regex) (creme extra)
          (only (creme http) http-exchange http-header http-failure? http-failure-kind)
          (only (creme uri) uri-encode-www-form)
          (only (creme time) current-us date->days date-valid?)
          (only (creme mime) utf8-decode parsedate-tz))
  (begin
    (define-record-type <jira>
      (jira-raw url token timeout agent offset)
      jira?
      (url jira-url)
      (token jira-token)
      (timeout jira-timeout)
      (agent jira-agent)
      (offset jira-offset set-jira-offset!))

    (define (trim-slashes s)
      (let loop ((s (string-trim s)))
        (if (string-suffix? s "/") (loop (substring s 0 (- (string-length s) 1))) s)))

    (define (make-jira url token . opts)
      (jira-raw (trim-slashes url) token (option-ref opts 'timeout 30) (option-ref opts 'user-agent "creme-jira/1") 0))

    (define (jira-clock-offset jira) (jira-offset jira))

    (define (text? x) (and (string? x) (not (string=? x ""))))
    (define (object? x) (and (pair? x) (pair? (car x)) (symbol? (caar x))))
    (define (objects xs) (if (and (list? xs) (not (object? xs))) (filter object? xs) '()))
    (define (id-text x) (cond ((string? x) x) ((exact-integer? x) (number->string x)) (else #f)))

    ;; ---- errors ---------------------------------------------------------------

    (define (jira-fail message kind status retry-after)
      (error message 'jira-error kind status retry-after))

    (define (jira-error? e)
      (and (error-object? e)
           (let ((irritants (error-object-irritants e)))
             (and (pair? irritants) (eq? (car irritants) 'jira-error) (= (length irritants) 4)))))

    (define (jira-error-kind e) (and (jira-error? e) (cadr (error-object-irritants e))))
    (define (jira-error-status e) (and (jira-error? e) (caddr (error-object-irritants e))))
    (define (jira-error-retry-after e) (and (jira-error? e) (cadddr (error-object-irritants e))))

    ;; Jira's {"errorMessages": [...], "errors": {field: text}} in one line, at most 300 characters; a text that is
    ;; no JSON with its whitespace normalized
    (define (jira-message text)
      (let ((data (guard (e (#t 'bad)) (json->data text 'exact))))
        (define (text-of x) (if (string? x) x (data->json x)))
        (string-take
          (cond ((eq? data 'bad) (string-normalize-spaces text))
                ((object? data)
                 (let ((messages (ref data 'errorMessages)) (errors (ref data 'errors)))
                   (string-join (append (cond ((string? messages) (list messages))
                                              ((object? messages) (map (lambda (p) (string-append (symbol->string (car p)) ": " (text-of (cdr p)))) messages))
                                              ((list? messages) (map text-of messages))
                                              (else '()))
                                        (if (object? errors)
                                            (map (lambda (p) (string-append (symbol->string (car p)) ": " (text-of (cdr p)))) errors)
                                            '()))
                                "; ")))
                (else ""))
          300)))

    (define (status-failure status what text retry-after write?)
      (let* ((detail (jira-message text))
             (message (string-append what ": HTTP " (number->string status)
                                     (if (string=? detail "") "" (string-append " (" detail ")")))))
        (cond ((memv status '(401 403)) (jira-fail message 'auth status #f))
              ((= status 429)
               (let ((seconds (and retry-after (string->number (string-trim retry-after)))))
                 (jira-fail message 'rate-limited status
                            (if (and (real? seconds) (finite? seconds)) (max 5 (min 3600 (exact (truncate seconds)))) 60))))
              ((and (>= status 300) (< status 400))
               (jira-fail (string-append what ": Jira redirects (HTTP " (number->string status) "); is the URL its base URL?")
                          'redirect status #f))
              ((and (= status 504) write?) (jira-fail message 'unknown-outcome status #f))
              ((>= status 500) (jira-fail message 'server status #f))
              ((= status 400) (jira-fail message 'invalid status #f))
              ((= status 404) (jira-fail message 'not-found status #f))
              (else (jira-fail message 'refused status #f)))))

    ;; ---- requests ---------------------------------------------------------------

    (define (http-date->us text)
      (let ((p (and text (parsedate-tz text))))
        (and p
             (let ((y (list-ref p 0)) (mo (list-ref p 1)) (d (list-ref p 2)) (h (list-ref p 3)) (mi (list-ref p 4))
                   (sec (list-ref p 5)) (tz (list-ref p 6)))
               (and tz (< (abs tz) 86400) (date-valid? y mo d) (<= 0 h 23) (<= 0 mi 59) (<= 0 sec 59)
                    (* (- (+ (* (date->days y mo d) 86400) (* h 3600) (* mi 60) sec) tz) 1000000))))))

    (define (strip-bom bv)
      (if (and (>= (bytevector-length bv) 3) (= (bytevector-u8-ref bv 0) #xef) (= (bytevector-u8-ref bv 1) #xbb)
               (= (bytevector-u8-ref bv 2) #xbf))
          (bytevector-copy bv 3)
          bv))

    (define (blank-bytes? bv)
      (let loop ((i 0))
        (or (= i (bytevector-length bv)) (and (memv (bytevector-u8-ref bv i) '(32 9 10 13 11 12)) (loop (+ i 1))))))

    (define (jira-request jira method path . opts)
      (let* ((query (option-ref opts 'query '()))
             (body (option-ref opts 'body #f))
             (write? (option-ref opts 'write #f))
             (url (string-append (jira-url jira) path
                                 (if (pair? query) (string-append "?" (uri-encode-www-form query 'rfc3986)) "")))
             (data (and body (data->json body)))
             (headers (append `(("Authorization" . ,(string-append "Bearer " (jira-token jira)))
                                ("Accept" . "application/json") ("User-Agent" . ,(jira-agent jira)))
                              (option-ref opts 'headers '())
                              (if data '(("Content-Type" . "application/json")) '())))
             (what (string-append method " " path)))
        (let-values (((status answer-headers raw)
                      (guard (e ((http-failure? e)
                                 (case (http-failure-kind e)
                                   ((timeout)
                                    (jira-fail (string-append what (if write? " timed out: it may have gone through" " timed out"))
                                               (if write? 'unknown-outcome 'timeout) #f #f))
                                   ((unreachable)
                                    (jira-fail (string-append "cannot reach Jira (" what "): " (error-object-message e))
                                               'unreachable #f #f))
                                   (else
                                    (jira-fail (string-append what ": the connection broke (" (error-object-message e) ")")
                                               (if write? 'unknown-outcome 'broken) #f #f)))))
                        (http-exchange method url headers data (jira-timeout jira)
                                       (lambda (status headers)
                                         (when (and (>= status 200) (< status 300))
                                           (let ((server (http-date->us (http-header headers "date"))))
                                             (when server (set-jira-offset! jira (- server (current-us)))))))))))
          (unless (and (>= status 200) (< status 300))
            (status-failure status what (utf8-decode raw) (http-header answer-headers "retry-after") write?))
          (let ((text (guard (e (#t #f)) (utf8->string (strip-bom raw)))))
            (if (blank-bytes? raw)
                #f
                (let ((data (and text (guard (e (#t 'bad))
                                        (if (option-ref opts 'exact #f) (json->data text 'exact) (json->data text))))))
                  (if (or (not text) (eq? data 'bad))
                      (jira-fail (string-append what ": the answer is not JSON") (if write? 'unknown-outcome 'parse) status #f)
                      data)))))))

    ;; ---- issues and comments ----------------------------------------------------

    (define (exact-of opts) (list 'exact (option-ref opts 'exact #f)))

    (define (jira-myself jira . opts) (apply jira-request jira "GET" "/rest/api/2/myself" (exact-of opts)))

    (define (jira-search jira jql . opts)
      (let ((fields (option-ref opts 'fields #f)))
        (apply jira-request jira "GET" "/rest/api/2/search"
               'query (append `((jql . ,jql) (startAt . ,(option-ref opts 'start 0)) (maxResults . ,(option-ref opts 'max 50)))
                              (if fields `((fields . ,fields)) '())
                              (if (option-ref opts 'changelog #f) '((expand . "changelog")) '()))
               (exact-of opts))))

    (define (jira-search-all jira jql . opts)
      (let ((limit (option-ref opts 'max 200)) (page (option-ref opts 'page 50)))
        (let loop ((out '()))
          (if (>= (length out) limit)
              out
              (let* ((data (apply jira-search jira jql 'start (length out) 'max (min page (- limit (length out))) opts))
                     (issues (objects (ref data 'issues)))
                     (total (ref data 'total))
                     (out (append out issues)))
                (if (or (null? issues) (and (exact-integer? total) (>= (length out) total)))
                    out
                    (loop out)))))))

    (define (jira-issue jira key . opts)
      (let ((fields (option-ref opts 'fields #f)))
        (apply jira-request jira "GET" (string-append "/rest/api/2/issue/" key)
               'query (append (if fields `((fields . ,fields)) '())
                              (if (option-ref opts 'changelog #f) '((expand . "changelog")) '()))
               (exact-of opts))))

    (define (jira-comments jira key . opts)
      (let loop ((out '()) (start (option-ref opts 'from 0)) (total #f))
        (if (and total (>= start total))
            out
            (let* ((data (jira-request jira "GET" (string-append "/rest/api/2/issue/" key "/comment")
                                       'query `((startAt . ,start) (maxResults . 100))))
                   (page (objects (ref data 'comments)))
                   (total (if (exact-integer? (ref data 'total)) (ref data 'total) 0)))
              (if (null? page) out (loop (append out page) (+ start (length page)) total))))))

    (define (jira-issue-comments jira issue)
      (let* ((block (ref issue 'fields 'comment))
             (have (objects (ref block 'comments)))
             (total (ref block 'total)))
        (if (and (exact-integer? total) (> total (length have)))
            (append have (jira-comments jira (ref issue 'key) 'from (length have)))
            have)))

    (define (jira-add-comment jira key body)
      (jira-request jira "POST" (string-append "/rest/api/2/issue/" key "/comment") 'body `((body . ,body)) 'write #t))

    (define (jira-transitions jira key)
      (objects (ref (jira-request jira "GET" (string-append "/rest/api/2/issue/" key "/transitions")) 'transitions)))

    (define (jira-pick-transition transitions wanted)
      (let* ((low (string-downcase wanted))
             (wanted? (lambda (name) (and (string? name) (string=? (string-downcase name) low)))))
        (or (any (lambda (t) (and (wanted? (ref t 'name)) t)) transitions)
            (any (lambda (t) (and (wanted? (ref t 'to 'name)) t)) transitions))))

    (define (jira-transition-for jira key wanted) (jira-pick-transition (jira-transitions jira key) wanted))

    (define (jira-transition! jira key id)
      (jira-request jira "POST" (string-append "/rest/api/2/issue/" key "/transitions")
                    'body `((transition . ((id . ,(id-text id))))) 'write #t))

    ;; ---- people and mentions ----------------------------------------------------

    (define (jira-user-search jira query . opts)
      (objects (apply jira-request jira "GET" "/rest/api/2/user/search"
                      'query `((username . ,query) (maxResults . ,(option-ref opts 'max 5))) (exact-of opts))))

    (define (jira-issue-users jira key query . opts)
      (objects (apply jira-request jira "GET" "/rest/api/2/user/viewissue/search"
                      'query `((issueKey . ,key) (username . ,query) (maxResults . ,(option-ref opts 'max 8)))
                      (exact-of opts))))

    (define (jira-mentionable? name)
      (and (text? name)
           (not (any (lambda (c) (or (memv c '(#\] #\[ #\|)) (char-whitespace? c))) (string->list name)))))

    (define (jira-mention name)
      (unless (jira-mentionable? name) (error "jira-mention: not a name a mention can hold" name))
      (string-append "[~" name "]"))

    (define mention-rx (regexp "(?i)\\[~(accountid:)?([^\\]\\n|]+)\\]"))

    (define (jira-mentions text)
      (let loop ((found (regexp-extract mention-rx text)) (seen '()) (out '()))
        (if (null? found)
            (reverse out)
            (let* ((m (car found))
                   (name (string-trim (caddr m)))
                   (low (string-downcase name)))
              (if (or (string=? name "") (member low seen))
                  (loop (cdr found) seen out)
                  (loop (cdr found) (cons low seen) (cons `((name . ,name) (account? . ,(and (cadr m) #t))) out)))))))

    ;; ---- comment reactions --------------------------------------------------------

    (define no-check '(("X-Atlassian-Token" . "no-check")))
    (define emoji-hex-rx (regexp "^[0-9a-f]{2,6}(?:-[0-9a-f]{2,6})*$"))

    (define (jira-reaction-emojis jira)
      (let* ((items (filter (lambda (e) (id-text (ref e 'id)))
                            (objects (ref (jira-request jira "GET" "/rest/internal/2/reactions/emojis" 'headers no-check)
                                          'emojis))))
             (order (lambda (e) (let ((o (ref e 'order))) (if (exact-integer? o) o 99)))))
        (filter (lambda (i) (regexp-matches? emoji-hex-rx i))
                (map (lambda (e) (string-downcase (id-text (ref e 'id))))
                     (list-sort-stable (lambda (a b) (< (order a) (order b))) items)))))

    ;; a stable insertion sort: the lists here are a handful long
    (define (list-sort-stable less? xs)
      (let insert-all ((xs xs) (out '()))
        (if (null? xs)
            out
            (insert-all (cdr xs)
                        (let insert ((ys out))
                          (cond ((null? ys) (list (car xs)))
                                ((less? (car xs) (car ys)) (cons (car xs) ys))
                                (else (cons (car ys) (insert (cdr ys))))))))))

    (define (all-digits? s) (and (text? s) (every (lambda (c) (char<=? #\0 c #\9)) (string->list s))))

    (define (jira-comment-reactions jira ids . opts)
      (let ((size (option-ref opts 'batch 10)))
        (let loop ((ids ids) (out '()))
          (if (null? ids)
              out
              (let* ((batch (take ids (min size (length ids))))
                     (data (jira-request jira "POST" "/rest/internal/2/reactions/view" 'headers no-check
                                         'body `((commentIds . ,(map (lambda (c) (if (all-digits? c) (string->number c) c)) batch))))))
                (loop (drop ids (length batch)) (append out (objects data))))))))

    (define (comment-number id) (if (string? id) (string->number id) id))

    (define (jira-react jira comment-id emoji-id)
      (jira-request jira "POST" "/rest/internal/2/reactions" 'headers no-check 'write #t
                    'body `((commentId . ,(comment-number comment-id)) (emojiId . ,emoji-id))))

    (define (jira-unreact jira comment-id emoji-id)
      (jira-request jira "DELETE" "/rest/internal/2/reactions" 'headers no-check 'write #t
                    'query `((commentId . ,(comment-number comment-id)) (emojiId . ,emoji-id))))

    (define (jira-emoji emoji-id)
      (let ((ident (string-trim (or (id-text emoji-id) ""))))
        (and (not (string=? ident "")) (<= (string-length ident) 60)
             (or (and (regexp-matches? emoji-hex-rx (string-downcase ident))
                      (guard (e (#t #f))
                        (list->string (map (lambda (part) (integer->char (string->number part 16)))
                                           (string-split (string-downcase ident) "-")))))
                 (string-append ":" ident ":")))))

    (define (jira-emoji-id emoji)
      (string-join (map (lambda (c) (number->string (char->integer c) 16))
                        (filter (lambda (c) (not (= (char->integer c) #xfe0f))) (string->list emoji)))
                   "-"))

    ;; ---- other ------------------------------------------------------------------

    (define key-rx (regexp "^[A-Z][A-Z0-9_]*-[0-9]+\\z"))
    (define (jira-issue-key? s) (and (string? s) (regexp-matches? key-rx s)))

    (define (jira-browse-url jira key) (string-append (jira-url jira) "/browse/" key))))
