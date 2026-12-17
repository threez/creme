;; ===========================================================================
;; (creme google api): Google's REST APIs with a bearer token: JSON in and
;; out, paging, retry, and failures with the kinds (creme google gog) uses.
;; The base of the Gmail, Chat, Drive and Calendar libraries when they talk
;; to Google directly instead of through gog.
;;
;;   (make-google-api token-source ['timeout 30] ['retries 2] ['sleep proc] ['base url])
;;       token-source is an access token (a string) or a procedure
;;       (lambda (scopes force?) token): scopes is the list of scope strings
;;       the call needs (#f when the caller gave none), force? is #t when
;;       the last token was refused (401) and a fresh one is wanted.
;;       timeout seconds for connecting and for each read and write; retries
;;       how many times a call is repeated after a 429, an unreachable host
;;       or, for a read, a 5xx or a broken connection (waiting for
;;       Retry-After, else 1, 2, 4 ... seconds; 'sleep replaces the wait).
;;       'base replaces a library's default host (https://gmail.googleapis.com ...); (google-api-base api) reads it, #f if none
;;   (google-request api method url ['scopes l] ['query alist] ['json data]
;;                   ['body text 'content-type t] ['headers alist] ['raw #t])
;;       one call: the answer's JSON as plain data (an empty answer: ()), or
;;       with 'raw the body's bytes. 'query pairs are appended to url (a
;;       list value repeats the key; #f and '() values are left out).
;;       'json sends data as the JSON body.
;;   (google-api? x) (google-api-timeout api)
;;   (google-fail kind status reason body message)
;;       raises a google error (for a library built on this one)
;;   (google-get api url . opts) (google-delete api url . opts)
;;   (google-post api url . opts) (google-put api url . opts) (google-patch api url . opts)
;;       google-request with that method
;;   (google-pages api url items-key ['query alist] ['max n] ['size n]
;;                 ['size-param "pageSize"] ['scopes l])
;;       the items (the answer's items-key lists) of every page, following
;;       nextPageToken, stopping once n are in (the list is cut to n)
;;
;; A failure raises an error object: (google-error? e), (google-error-kind e):
;;   auth            no token, 401, an expired or revoked token
;;   setup           the API is not enabled or the scopes are not enough
;;   forbidden       403: no permission
;;   rate-limited    429, or 403 for a rate or quota
;;   not-found       404
;;   invalid         400, 409, 412, 422 and the other 4xx: the request is refused
;;   timeout         a read ran out of time
;;   parse           the answer is no JSON
;;   transient       5xx, no connection or a broken one, for a read
;;   unknown-outcome a write that ran out of time, broke or got a 5xx: it may
;;                   have happened (every other kind of a write: it did not)
;; (google-error-status e) the HTTP status or #f, (google-error-reason e) the
;; API's reason ("rateLimitExceeded", "PERMISSION_DENIED") or #f,
;; (google-error-body e) the start of the answer's text or "".
;; creme-only (not icecreme): it uses (creme http)'s http-exchange.
;; ===========================================================================
(define-library (creme google api)
  (import (scheme base) (scheme char) (creme http) (creme data) (creme string) (creme extra) (creme process)
          (only (creme uri) uri-encode-www-form))
  (export make-google-api google-api? google-api-timeout google-api-base google-fail google-request google-get google-post google-put google-patch google-delete google-pages
          google-error? google-error-kind google-error-status google-error-reason google-error-body)
  (begin
    (define-record-type <google-api>
      (%make-api token-source timeout retries sleep base)
      google-api?
      (token-source api-token-source) (timeout api-timeout) (retries api-retries) (sleep api-sleep)
      (base google-api-base))

    (define (google-api-timeout api) (api-timeout api))

    (define (make-google-api token-source . opts)
      (%make-api token-source (option-ref opts 'timeout 30) (option-ref opts 'retries 2)
                 (option-ref opts 'sleep sleep!) (option-ref opts 'base #f)))

    ;; ---- errors ---------------------------------------------------------------

    (define (google-fail kind status reason body message)
      (error (string-take (string-append "google api: " message) 400)
             'google-error kind status reason (string-take body 2000)))

    (define (google-error? e)
      (and (error-object? e)
           (let ((irritants (error-object-irritants e)))
             (and (pair? irritants) (eq? (car irritants) 'google-error) (pair? (cdr irritants))))))
    (define (google-error-kind e) (and (google-error? e) (cadr (error-object-irritants e))))
    (define (google-error-status e) (and (google-error? e) (list-ref (error-object-irritants e) 2)))
    (define (google-error-reason e) (and (google-error? e) (list-ref (error-object-irritants e) 3)))
    (define (google-error-body e) (if (google-error? e) (list-ref (error-object-irritants e) 4) ""))

    (define (member-string? s l) (and (string? s) (member s l) #t))

    (define setup-reasons '("accessNotConfigured" "SERVICE_DISABLED" "insufficientPermissions"
                            "ACCESS_TOKEN_SCOPE_INSUFFICIENT" "insufficient_scope"))
    (define rate-reasons '("rateLimitExceeded" "userRateLimitExceeded" "quotaExceeded" "dailyLimitExceeded"
                           "RATE_LIMIT_EXCEEDED" "RESOURCE_EXHAUSTED"))

    ;; the kind of an HTTP failure
    (define (kind-of status reason write?)
      (cond ((= status 401) 'auth)
            ((= status 429) 'rate-limited)
            ((= status 403) (cond ((member-string? reason setup-reasons) 'setup)
                                  ((member-string? reason rate-reasons) 'rate-limited)
                                  (else 'forbidden)))
            ((= status 404) 'not-found)
            ((>= status 500) (if write? 'unknown-outcome 'transient))
            (else 'invalid)))

    ;; Google's error answer: {"error": {"code", "message", "status", "errors": [{"reason"}], "details": [{"reason"}]}}
    (define (error-details text)
      (let* ((data (guard (e (#t #f)) (json->data text)))
             (err (and (pair? data) (ref data 'error))))
        (if (pair? err)
            (values (let ((r (or (ref err 'errors 0 'reason) (ref err 'details 0 'reason) (ref err 'status))))
                      (and (string? r) r))
                    (let ((m (ref err 'message))) (if (string? m) m "")))
            (values #f (if (and (pair? data) (string? (ref data 'error_description))) (ref data 'error_description) "")))))

    ;; ---- requests -------------------------------------------------------------

    (define (query-value-pairs key v)
      (cond ((not v) '())
            ((null? v) '())
            ((list? v) (apply append (map (lambda (x) (query-value-pairs key x)) v)))
            (else (list (cons key v)))))

    (define (with-query url query)
      (let ((pairs (apply append (map (lambda (p) (query-value-pairs (car p) (cdr p))) query))))
        (if (null? pairs)
            url
            (string-append url (if (string-contains? url "?") "&" "?") (uri-encode-www-form pairs 'rfc3986)))))

    (define (token-for api scopes force?)
      (let ((source (api-token-source api)))
        (if (procedure? source) (source scopes force?) source)))

    (define (write-method? method) (not (member method '("GET" "HEAD"))))

    (define (retry-wait headers attempt)
      (let* ((v (http-header headers "retry-after"))
             (n (and v (string->number (string-trim v)))))
        (if (and n (>= n 0)) (min n 60) (min 30 (expt 2 attempt)))))

    ;; one exchange: (values status headers bytes), or raises a google-error for a network failure
    (define (exchange api method url headers body write?)
      (guard (e ((http-failure? e)
                 (let ((kind (http-failure-kind e)))
                   (google-fail (cond ((eq? kind 'unreachable) 'transient)
                                      (write? 'unknown-outcome)
                                      ((eq? kind 'timeout) 'timeout)
                                      (else 'transient))
                                #f (symbol->string kind) "" (error-object-message e)))))
        (http-exchange method url headers body (api-timeout api) (lambda (status headers) #t))))

    (define (google-request api method url . opts)
      (let* ((scopes (option-ref opts 'scopes #f))
             (full-url (with-query url (option-ref opts 'query '())))
             (json (option-ref opts 'json #f))
             (body (cond (json (data->json json)) (else (option-ref opts 'body #f))))
             (content-type (if json "application/json" (option-ref opts 'content-type "text/plain; charset=UTF-8")))
             (raw? (option-ref opts 'raw #f))
             (write? (write-method? method))
             (extra (option-ref opts 'headers '())))
        (let attempt ((n 0) (force? #f))
          (let* ((token (token-for api scopes force?))
                 (headers (append (list (cons "Authorization" (string-append "Bearer " token))
                                        (cons "Accept" (if raw? "*/*" "application/json")))
                                  (if body (list (cons "Content-Type" content-type)) '())
                                  extra)))
            (let-values (((status response-headers bytes)
                          (guard (e ((and (google-error? e) (< n (api-retries api))
                                          (if write?
                                              (equal? (google-error-reason e) "unreachable")
                                              (eq? (google-error-kind e) 'transient)))
                                     (values #f #f e)))
                            (exchange api method full-url headers body write?))))
              (cond
                ((not status)
                 ((api-sleep api) (retry-wait '() n))
                 (attempt (+ n 1) force?))
                ((and (= status 401) (procedure? (api-token-source api)) (not force?))
                 (attempt n #t))
                ((and (or (= status 429) (and (>= status 500) (not write?))) (< n (api-retries api)))
                 ((api-sleep api) (retry-wait response-headers n))
                 (attempt (+ n 1) force?))
                ((and (>= status 200) (< status 300))
                 (if raw? bytes (parse-answer bytes status)))
                (else
                 (let ((text (utf8->string bytes)))
                   (let-values (((reason message) (error-details text)))
                     (google-fail (kind-of status reason write?) status reason text
                                  (string-append (number->string status) (if (string=? message "") "" (string-append " " message)))))))))))))

    (define (parse-answer bytes status)
      (let ((text (string-trim (utf8->string bytes))))
        (if (string=? text "")
            '()
            (guard (e (#t (google-fail 'parse status #f text "the answer is no JSON")))
              (json->data text)))))

    (define (google-get api url . opts) (apply google-request api "GET" url opts))
    (define (google-delete api url . opts) (apply google-request api "DELETE" url opts))
    (define (google-post api url . opts) (apply google-request api "POST" url opts))
    (define (google-put api url . opts) (apply google-request api "PUT" url opts))
    (define (google-patch api url . opts) (apply google-request api "PATCH" url opts))

    (define (google-pages api url items-key . opts)
      (let ((limit (option-ref opts 'max #f))
            (query (option-ref opts 'query '()))
            (size (option-ref opts 'size #f))
            (size-param (option-ref opts 'size-param "pageSize"))
            (scopes (option-ref opts 'scopes #f)))
        (let loop ((items '()) (token #f))
          (let* ((data (google-get api url 'scopes scopes
                                   'query (append query
                                                  (if size (list (cons size-param size)) '())
                                                  (if token (list (cons "pageToken" token)) '()))))
                 (found (let ((v (ref data items-key))) (if (list? v) v '())))
                 (items (append items found))
                 (next (let ((t (ref data 'nextPageToken))) (and (string? t) (not (string=? t "")) t))))
            (cond ((and limit (>= (length items) limit)) (take items limit))
                  ((or (not next) (null? found)) items)
                  (else (loop items next)))))))))
