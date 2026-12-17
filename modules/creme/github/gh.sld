;; ===========================================================================
;; (creme github gh): gh, GitHub's command line, from a creme program: its
;; JSON as data, the REST API with paging, several calls at once, and one
;; table of what a failure means.
;;
;;   (make-gh ['path p] ['keyring #f] ['timeout seconds])
;;       a handle: the gh program ($GH_PATH, else /opt/homebrew/bin/gh when
;;       it is there, else gh on PATH) and the default timeout (60 s). gh
;;       runs without GITHUB_TOKEN and GH_TOKEN, so it uses its own login
;;       (the keyring's); 'keyring #f keeps them.
;;   (gh-run gh args ['input text] ['timeout s] ['text #t])
;;       runs gh: its output as JSON data when it is JSON, else as text
;;       (trimmed), #f when it printed nothing. 'input is its stdin; 'text
;;       #t gives the output as text always (gh api user --jq .login).
;;   (gh-json gh args ['input text] ['timeout s])
;;       the same, but output that is no JSON is a parse error.
;;   (gh-api gh path ['method "POST"] ['input data] ['paginate #t]
;;           ['timeout s])
;;       `gh api`: data as the request body (written as JSON, or a string as
;;       it is) and the answer as data. 'paginate follows every page (gh's
;;       --paginate --slurp): the items of all pages in one list when the
;;       pages are lists, else the list of pages.
;;   (gh-run-all gh list-of-args ['workers n] ['timeout s])
;;       several gh-run at once, at most n (6) at a time: a list in the
;;       same order of each one's data or its gh error object.
;;   Each takes 'empty-ok #f (no output is a parse error); 'exact #t: JSON
;;   null and {} read as json-null and json-empty-object ((creme data)),
;;   not #f and (); 'chdir dir: gh runs there (gh pr create in a
;;   worktree); 'env alist: more environment.
;;   (gh-error? e) (gh-error-kind e) (gh-error-output e)
;;       a gh failure (an error object; its message is the last line gh
;;       printed), all gh printed about it (stderr, else stdout; #f for a
;;       failure of its own) and its kind, read from the last line, else
;;       from all of the output: missing (gh is not there), timeout, auth
;;       (exit 4, "gh auth login", 401, bad credentials), rate-limited
;;       (rate limit, 429), not-found (404, "Could not resolve"), forbidden
;;       (403), invalid (422, validation failed), parse, failed (any other).
;;
;; Runs programs: not for sandboxed scripts (bin/creme only).
;; ===========================================================================
(define-library (creme github gh)
  (export make-gh gh? gh-path gh-timeout gh-run gh-json gh-api gh-run-all gh-error? gh-error-kind gh-error-output)
  (import (scheme base) (scheme char) (scheme file) (scheme process-context)
          (creme command) (creme data) (creme string) (creme extra))
  (begin
    (define-record-type <gh>
      (gh-raw path keyring timeout)
      gh?
      (path gh-path)
      (keyring gh-keyring?)
      (timeout gh-timeout))

    (define (default-path)
      (let ((p (get-environment-variable "GH_PATH")))
        (cond ((and p (not (string=? p ""))) p)
              ((file-exists? "/opt/homebrew/bin/gh") "/opt/homebrew/bin/gh")
              (else "gh"))))

    (define (make-gh . opts)
      (gh-raw (option-ref opts 'path (default-path)) (option-ref opts 'keyring #t) (option-ref opts 'timeout 60)))

    ;; ---- errors ---------------------------------------------------------------

    ;; output: all gh printed about it, when there is any
    (define (gh-fail message kind . output)
      (error (string-take message 400) 'gh-error kind (and (pair? output) (string-take (car output) 4000))))

    (define (gh-error? e)
      (and (error-object? e)
           (let ((irritants (error-object-irritants e)))
             (and (pair? irritants) (eq? (car irritants) 'gh-error) (pair? (cdr irritants))))))

    (define (gh-error-kind e) (and (gh-error? e) (cadr (error-object-irritants e))))
    (define (gh-error-output e)
      (and (gh-error? e) (let ((irritants (error-object-irritants e))) (and (> (length irritants) 2) (list-ref irritants 2)))))

    (define (has-any? low words) (any (lambda (w) (string-contains? low w)) words))

    (define (kind-of message code)
      (let ((low (string-downcase message)))
        (cond ((has-any? low '("rate limit" "429")) 'rate-limited)
              ((or (eqv? code 4) (has-any? low '("gh auth login" "401" "bad credentials" "authentication required")))
               'auth)
              ((has-any? low '("404" "not found" "could not resolve")) 'not-found)
              ((has-any? low '("403" "forbidden" "must have admin rights" "resource not accessible")) 'forbidden)
              ((has-any? low '("422" "validation failed" "unprocessable")) 'invalid)
              (else 'failed))))

    ;; what gh printed about a failure: stderr, or stdout when stderr is empty; its last line is the message
    (define (failure-output r)
      (let ((err (string-trim (ref r 'stderr))))
        (if (string=? err "") (string-trim (ref r 'stdout)) err)))

    (define (last-line r)
      (let ((lines (string-lines (failure-output r))))
        (and (pair? lines) (string-take (last lines) 300))))

    ;; the program could not start because it is not there (a missing TMPDIR or working directory says
    ;; "No such file" too, and is not this)
    (define (missing-program? e gh)
      (and (error-object? e) (not (gh-error? e)) (string-contains? (error-object-message e) "No such file")
           (not (file-exists? (gh-path gh)))))

    (define (missing gh) (gh-fail (string-append "gh not found at " (gh-path gh)) 'missing))

    (define (first-words args)
      (string-join (let loop ((xs args) (n 0)) (if (or (null? xs) (= n 3)) '() (cons (car xs) (loop (cdr xs) (+ n 1)))))
                   " "))

    ;; ---- running gh -----------------------------------------------------------

    (define (env-of gh) (if (gh-keyring? gh) '(("GITHUB_TOKEN" . #f) ("GH_TOKEN" . #f)) '()))

    ;; opts: 'input (stdin), 'chdir (its working directory), 'env (more environment, after the token rule)
    (define (command-of gh args timeout opts)
      (let ((input (option-ref opts 'input #f)) (dir (option-ref opts 'chdir #f)))
        (append (list (gh-path gh) args 'timeout timeout 'env (append (env-of gh) (option-ref opts 'env '())))
                (if input (list 'input input) '())
                (if dir (list 'chdir dir) '()))))

    ;; a finished call -> its output (JSON data, text or #f), or a gh error raised; json? refuses text
    ;; opts: 'exact, 'text (the output as text, never JSON), 'empty-ok (#f: no output is a parse error)
    (define (outcome r args timeout json? opts)
      (cond ((ref r 'timed-out)
             (gh-fail (string-append "gh " (first-words args) " timed out after " (number->string timeout) "s") 'timeout))
            ((not (eqv? (ref r 'exit) 0))
             (let* ((message (or (last-line r) (string-append "gh exited " (number->string (ref r 'exit)))))
                    (kind (kind-of message (ref r 'exit))))
               ;; the last line names nothing specific: all of the output may
               (gh-fail message (if (eq? kind 'failed) (kind-of (failure-output r) (ref r 'exit)) kind) (failure-output r))))
            (else
             (let ((out (string-trim (ref r 'stdout))))
               (cond ((and (string=? out "") (option-ref opts 'empty-ok #t)) #f)
                     ((string=? out "") (gh-fail (string-append "gh " (first-words args) " returned nothing") 'parse))
                     ((and (not json?) (option-ref opts 'text #f)) out)
                     (else (guard (e (#t (if json?
                                             (gh-fail (string-append "gh " (first-words args) " returned no JSON") 'parse)
                                             out)))
                             (if (option-ref opts 'exact #f) (json->data out 'exact) (json->data out)))))))))

    (define (call gh args opts json?)
      (let ((timeout (option-ref opts 'timeout (gh-timeout gh))))
        (outcome (guard (e ((missing-program? e gh) (missing gh)))
                   (apply command-run (command-of gh args timeout opts)))
                 args timeout json? opts)))

    (define (gh-run gh args . opts) (call gh args opts #f))

    (define (gh-json gh args . opts) (call gh args opts #t))

    (define (gh-api gh path . opts)
      (let* ((method (option-ref opts 'method #f))
             (input (option-ref opts 'input #f))
             (paginate? (option-ref opts 'paginate #f))
             (args (append (list "api" path)
                           (if method (list "-X" method) '())
                           (if paginate? '("--paginate" "--slurp") '())
                           (if input '("--input" "-") '())))
             (body (cond ((not input) #f) ((string? input) input) (else (data->json input))))
             (data (call gh args (append (list 'input body) opts) #t)))
        (if (and paginate? (list? data) (every json-array? data))
            (apply append data)
            data)))

    ;; JSON arrays and objects are both lists; an object's items are (symbol . value)
    (define (json-array? x) (and (list? x) (not (and (pair? x) (pair? (car x)) (symbol? (caar x))))))

    (define (gh-run-all gh requests . opts)
      (let ((workers (option-ref opts 'workers 6))
            (timeout (option-ref opts 'timeout (gh-timeout gh))))
        (let loop ((requests requests) (out '()))
          (if (null? requests)
              (reverse out)
              (let* ((batch (take requests (min workers (length requests))))
                     (results (guard (e ((missing-program? e gh)
                                         (map (lambda (args) (guard (e (#t e)) (missing gh))) batch)))
                                (command-run-all (map (lambda (args) (command-of gh args timeout opts)) batch)))))
                (loop (drop requests (length batch))
                      (append (reverse (map (lambda (r args)
                                              (if (error-object? r)
                                                  r
                                                  (guard (e ((gh-error? e) e)) (outcome r args timeout #f opts))))
                                            results batch))
                              out)))))))))
