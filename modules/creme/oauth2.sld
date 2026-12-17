;; ===========================================================================
;; (creme oauth2): the OAuth 2.0 authorization-code flow with PKCE (RFC 6749,
;; RFC 7636) as a client: build the consent URL, exchange the code, refresh
;; an access token, revoke. Generic (no provider is built in) and without
;; storage: the caller keeps the client secret and the refresh token.
;;
;;   (oauth2-pkce)                   (values verifier challenge): a random
;;                                   code verifier and its S256 challenge
;;   (oauth2-random-state)           an unguessable `state` for one flow
;;   (oauth2-authorization-url auth-url client-id redirect-uri scopes
;;                             ['state s] ['challenge c] ['login-hint h]
;;                             ['extra ((name . value) ...)])
;;       the URL the person opens; scopes is a list of scope strings;
;;       'extra for a provider's own parameters (Google: access_type
;;       offline, prompt consent)
;;   (oauth2-exchange-code token-url client-id client-secret code
;;                         redirect-uri ['verifier v] ['now t])
;;       trades the code from the redirect for a token
;;   (oauth2-refresh token-url client-id client-secret refresh-token
;;                   ['scopes list] ['now t])
;;       a new access token; 'scopes asks for a subset of what was
;;       granted (RFC 6749 section 6), so the token can do less
;;   (oauth2-revoke revoke-url token)
;;       asks the provider to revoke a refresh or access token
;;
;; A token is plain data, ((access_token . "...") (refresh_token . "..." or
;; absent) (expires_at . epoch-seconds) (scope . "a b") (token_type . "...")):
;;   (oauth2-token-access t) (oauth2-token-refresh t) (oauth2-token-expires-at t)
;;   (oauth2-token-scopes t)         the granted scopes as a list
;;   (oauth2-token-expired? t ['margin 60] ['now t])
;;       true when it runs out within margin seconds
;; A refresh answer has no refresh token: the caller keeps the old one.
;;
;; A failure raises an error object; (oauth2-error? e), (oauth2-error-kind e)
;; one of
;;   invalid-grant   the code or refresh token is expired, revoked or used
;;   invalid-client  the client id or secret is wrong
;;   invalid-scope   a scope is unknown or was not granted
;;   invalid-request unauthorized-client unsupported  the other RFC 6749 errors
;;   server          the provider answered 5xx or 429: try again later
;;   unreachable     no answer
;;   failed          anything else
;; (oauth2-error-status e) the HTTP status or #f, (oauth2-error-description e)
;; the provider's error_description or "".
;; creme-only (not icecreme): it uses (creme http).
;; ===========================================================================
(define-library (creme oauth2)
  (import (scheme base) (scheme cxr) (scheme time) (creme http) (creme data) (creme extra) (creme string)
          (creme digest) (creme secure-random) (only (creme mime) base64-encode-bytes)
          (only (creme uri) uri-encode-www-form uri-percent-encode))
  (export oauth2-pkce oauth2-random-state oauth2-authorization-url oauth2-exchange-code oauth2-refresh
          oauth2-revoke oauth2-token-access oauth2-token-refresh oauth2-token-expires-at oauth2-token-scopes
          oauth2-token-expired? oauth2-error? oauth2-error-kind oauth2-error-status oauth2-error-description)
  (begin
    (define (base64url bv)
      (string-translate (base64-encode-bytes bv) '((#\+ . "-") (#\/ . "_") (#\= . ""))))

    (define (hex->bytevector hex)
      (let ((out (make-bytevector (quotient (string-length hex) 2) 0)))
        (let loop ((i 0))
          (when (< i (bytevector-length out))
            (bytevector-u8-set! out i (string->number (substring hex (* 2 i) (+ 2 (* 2 i))) 16))
            (loop (+ i 1))))
        out))

    (define (oauth2-pkce)
      (let ((verifier (secure-random-hex 32)))   ; 64 characters, all unreserved
        (values verifier (base64url (hex->bytevector (digest-sha256 verifier))))))

    (define (oauth2-random-state) (secure-random-hex 16))

    ;; ---- errors ---------------------------------------------------------------

    (define (oauth2-fail kind status description)
      (error (string-append "oauth2: " (symbol->string kind)
                            (if (string=? description "") "" (string-append ": " description)))
             'oauth2-error kind status description))

    (define (oauth2-error? e)
      (and (error-object? e)
           (let ((irritants (error-object-irritants e)))
             (and (pair? irritants) (eq? (car irritants) 'oauth2-error) (pair? (cdr irritants))))))
    (define (oauth2-error-kind e) (cadr (error-object-irritants e)))
    (define (oauth2-error-status e) (caddr (error-object-irritants e)))
    (define (oauth2-error-description e) (cadddr (error-object-irritants e)))

    (define error-kinds
      '(("invalid_grant" . invalid-grant) ("invalid_client" . invalid-client) ("invalid_scope" . invalid-scope)
        ("invalid_request" . invalid-request) ("unauthorized_client" . unauthorized-client)
        ("unsupported_grant_type" . unsupported) ("unsupported_response_type" . unsupported)
        ("unsupported_token_type" . unsupported)))

    ;; ---- the requests ---------------------------------------------------------

    (define (field-of answer name) (cdr (assoc name answer)))

    (define (post-form url fields)
      (guard (e ((oauth2-error? e) (raise e))
                ((error-object? e) (oauth2-fail 'unreachable #f (error-object-message e))))
        (http-post url (uri-encode-www-form fields)
                   '(("Content-Type" . "application/x-www-form-urlencoded") ("Accept" . "application/json")))))

    (define (text-or-empty x) (if (string? x) x ""))

    (define (json-object? x) (and (pair? x) (pair? (car x)) (symbol? (caar x))))

    ;; the answer's data as plain data, or #f when it is no JSON object
    (define (answer-data answer)
      (let ((data (guard (e (#t #f)) (json->data (field-of answer "body")))))
        (and (json-object? data) data)))

    ;; a token request: the token, or an oauth2 error
    (define (token-request url fields now)
      (let* ((answer (post-form url fields))
             (status (field-of answer "status"))
             (data (answer-data answer)))
        (cond ((and (>= status 200) (< status 300) data (string? (ref data 'access_token)))
               (make-token data now))
              (else
               (let* ((code (and data (ref data 'error)))
                      (known (and (string? code) (assoc code error-kinds)))
                      (description (text-or-empty (and data (ref data 'error_description)))))
                 (oauth2-fail (cond (known (cdr known))
                                    ((or (>= status 500) (= status 429)) 'server)
                                    (else 'failed))
                              status
                              (if (and (string=? description "") (string? code)) code description)))))))

    (define (make-token data now)
      (append (list (cons 'access_token (ref data 'access_token)))
              (if (string? (ref data 'refresh_token)) (list (cons 'refresh_token (ref data 'refresh_token))) '())
              (list (cons 'expires_at (+ now (if (number? (ref data 'expires_in)) (ref data 'expires_in) 3600)))
                    (cons 'scope (text-or-empty (ref data 'scope)))
                    (cons 'token_type (if (string? (ref data 'token_type)) (ref data 'token_type) "Bearer")))))

    (define (now-of opts) (option-ref opts 'now (exact->inexact (current-second))))

    ;; a query string with spaces as %20 (a consent URL is read by people and by strict servers)
    (define (query-string pairs)
      (string-join (map (lambda (p) (string-append (uri-percent-encode (car p)) "=" (uri-percent-encode (cdr p)))) pairs) "&"))

    (define (oauth2-authorization-url auth-url client-id redirect-uri scopes . opts)
      (let ((state (option-ref opts 'state #f))
            (challenge (option-ref opts 'challenge #f))
            (hint (option-ref opts 'login-hint #f)))
        (string-append
          auth-url (if (string-contains? auth-url "?") "&" "?")
          (query-string
            (append (list (cons "response_type" "code") (cons "client_id" client-id)
                          (cons "redirect_uri" redirect-uri) (cons "scope" (string-join scopes " ")))
                    (if state (list (cons "state" state)) '())
                    (if challenge (list (cons "code_challenge" challenge) (cons "code_challenge_method" "S256")) '())
                    (if hint (list (cons "login_hint" hint)) '())
                    (option-ref opts 'extra '()))))))

    (define (oauth2-exchange-code token-url client-id client-secret code redirect-uri . opts)
      (let ((verifier (option-ref opts 'verifier #f)))
        (token-request token-url
                       (append (list (cons "grant_type" "authorization_code") (cons "code" code)
                                     (cons "redirect_uri" redirect-uri) (cons "client_id" client-id)
                                     (cons "client_secret" client-secret))
                               (if verifier (list (cons "code_verifier" verifier)) '()))
                       (now-of opts))))

    (define (oauth2-refresh token-url client-id client-secret refresh-token . opts)
      (let ((scopes (option-ref opts 'scopes #f)))
        (token-request token-url
                       (append (list (cons "grant_type" "refresh_token") (cons "refresh_token" refresh-token)
                                     (cons "client_id" client-id) (cons "client_secret" client-secret))
                               (if scopes (list (cons "scope" (string-join scopes " "))) '()))
                       (now-of opts))))

    (define (oauth2-revoke revoke-url token)
      (let* ((answer (post-form revoke-url (list (cons "token" token))))
             (status (field-of answer "status")))
        (if (and (>= status 200) (< status 300))
            #t
            (let ((data (answer-data answer)))
              (oauth2-fail 'failed status (text-or-empty (and data (ref data 'error_description))))))))

    ;; ---- tokens ---------------------------------------------------------------

    (define (oauth2-token-access t) (cdr (assq 'access_token t)))
    (define (oauth2-token-refresh t) (let ((p (assq 'refresh_token t))) (and p (cdr p))))
    (define (oauth2-token-expires-at t) (cdr (assq 'expires_at t)))
    (define (oauth2-token-scopes t)
      (let ((s (cdr (assq 'scope t)))) (if (string=? s "") '() (string-split s " "))))
    (define (oauth2-token-expired? t . opts)
      (<= (oauth2-token-expires-at t) (+ (now-of opts) (option-ref opts 'margin 60))))))
