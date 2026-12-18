;; ===========================================================================
;; (creme google gmail): Gmail through gog (see (creme google gog)) or
;; straight through Google's REST API (see (creme google api)): the Gmail
;; API's messages and threads as data, their bodies, files and reactions,
;; history since a point, labels and marks, and sending.
;;
;; The first argument of every call that talks to Gmail is a handle: from
;; make-gog (gog does the work) or from make-google-api (REST; the token
;; needs the Gmail scopes, and 'base on the handle replaces
;; https://gmail.googleapis.com). The calls and their answers are the same;
;; what differs is listed under "Over REST" below. Failures: (gmail-error?
;; e) is true for gog's and for REST's, (gmail-error-kind e) is the kind of
;; either (gog-error-kind's table: missing timeout parse auth setup
;; forbidden rate-limited not-found invalid too-large unknown-outcome
;; transient).
;;
;; A message here is the Gmail API's message resource as `gog gmail raw`
;; gives it: id, threadId, labelIds, historyId, internalDate, payload (the
;; MIME tree: mimeType, filename, headers, body {data, attachmentId, size},
;; parts). Reads raise gog errors (gog-error?, gog-error-kind).
;;
;; Reading (gog is a handle from make-gog):
;;   (gmail-message gog id ['format "full"|"metadata"|"minimal"])
;;       one message (gog gmail raw)
;;   (gmail-thread gog id)
;;       a thread's messages, oldest first, each whole (gog gmail thread get
;;       --full)
;;   (gmail-search-threads gog query ['max n] ['page token])
;;       (values thread-ids next-page): one page of a search, newest first
;;   (gmail-thread-ids gog query ['max 200])
;;       the ids of up to max threads, page after page
;;   (gmail-search-messages gog query ['max n] ['all #t] ['body #t]
;;                          ['headers "List-Id,..."] ['recipients #t])
;;       (values messages more?): gog's own short form of each message (id,
;;       threadId, from, to, subject, date, labels, and body or headers
;;       when asked for); 'all reads every page
;;   (gmail-history gog since ['max 500] ['skip-labels l] ['keep-labels l])
;;       (values added changes newest) since a history id, as
;;       gmail-history-changes reads them
;;   (gmail-history-data gog since ['max 500] ['exact #t])
;;       the history answer itself (all pages), for gmail-history-changes
;;   (gmail-history-expired? e)
;;       whether a gmail-history failure means the history id is too old
;;   (gmail-history-id gog [message-id])
;;       the history id of a message, else of the newest message anywhere;
;;       #f in an empty mailbox
;;   (gmail-labels gog ['timeout s]) the mailbox's labels (name, id, type ...)
;;
;; A message's parts (pure: no gog):
;;   (gmail-headers m)            the headers of a message or of a part, as
;;                                (lowercase-name . value), in order
;;   (gmail-header m name)        the first value of a header, #f if none
;;   (gmail-parts m)              every part of the payload, the top first
;;   (gmail-part-bytes part)      its body's bytes (base64url), #u8() if none
;;   (gmail-part-text part)       those bytes as text in the part's charset
;;   (gmail-body m)               (values text html files): the first
;;                                text/plain and text/html part not a file,
;;                                and each file: ((id . part-id-or-…)
;;                                (filename . f) (mime . m) (size . n)
;;                                (inline . #t/#f) [(part . id)]
;;                                [(attachment . id)] [(content-id . c)])
;;   (gmail-find-part m ['part id] ['filename f] ['size n])
;;                                the part with that part id; else the one
;;                                with that filename (and size when given)
;;   (gmail-reaction m)           the emoji of a Gmail reaction mail, else #f
;;   gmail-reaction-type          its part's MIME type
;;   (gmail-history-changes data ['skip-labels l] ['keep-labels l])
;;                                (values added changes newest) of a
;;                                history answer: the ids of the messages
;;                                added (not in skip-labels, DRAFT SPAM
;;                                TRASH CHAT; in keep-labels, INBOX SENT,
;;                                when they carry labels), the changes to
;;                                others (((message . id) (unread . #t/#f))
;;                                or ((message . id) (deleted . #t))), and
;;                                the newest history id (#f: none)
;;   (gmail-web-url id ['account email] ['user n])
;;                                a thread or message on Gmail's web
;;
;; Writing (each enables only its own gog command):
;;   (gmail-send gog 'text t ['html h] ['to list] ['cc list] ['bcc list]
;;               ['subject s] ['reply-to message-id] ['reply-all #t]
;;               ['from address] ['signature #t | 'signature-file path]
;;               ['attach paths] ['thread id] ['timeout s])
;;       sends a mail (with 'reply-to, an answer in its thread; 'reply-all
;;       with no 'to answers everyone) -> gog's answer; see gmail-sent-ids
;;   (gmail-forward gog message-id 'to list 'text t ['html h] ['cc list]
;;                  ['bcc list] ['from address] ['signature #t] ['attach l])
;;   (gmail-send-raw gog mail ['thread id])
;;       sends a whole RFC 5322 mail (a string or bytevector)
;;   (gmail-sent-ids answer)      (values message-id thread-id) of a send's
;;                                answer, #f for what it does not say
;;   (gmail-reaction-mail 'from a 'to list ['cc list] 'in-reply-to id
;;                        'emoji e ['subject s] ['references "<a> <b>"])
;;       a reaction mail as Gmail writes one, for gmail-send-raw; a line
;;       break in a header value is an error unless it folds (a space or
;;       tab after it)
;;   Each of these takes ['timeout s] for its write (default: the handle's):
;;   (gmail-mark-read gog message-ids)
;;   (gmail-archive-thread gog thread-id)
;;   (gmail-modify-thread gog thread-id ['add labels] ['remove labels])
;;   (gmail-ensure-label gog name)  makes the label unless it exists: #t
;;                                  when it made it
;;   (gmail-download gog message-id attachment-id path ['max-bytes n])
;;       a file of a message to path (gog-download; too-large past n)
;;
;; Over REST:
;;   - gmail-search-messages gives {id, threadId} of each message; with
;;     'body, 'headers or 'recipients each message is read and given in
;;     gog's short form (id threadId from subject date labels [to cc]
;;     [headers] [body]); 'all reads every page.
;;   - Sending builds the RFC 5322 mail itself: text and HTML, attachments
;;     ('attach paths), a reply's To (Reply-To, else From), Cc (reply-all),
;;     Subject, In-Reply-To and References and its thread. 'from defaults to
;;     the account's address. 'signature-file is a text or HTML file;
;;     'signature #t asks Gmail for the send-as address's own, which needs
;;     the gmail.settings.basic scope. gmail-forward puts the original's
;;     text under the note, and does not carry its attachments.
;;   - gmail-modify-thread takes label names (a system label is its own id).
;;   - A write that ran out of time or got a 5xx is unknown-outcome: it may
;;     have happened, and nothing repeats it.
;;
;; Runs programs (with gog) or opens connections: not for sandboxed scripts
;; (bin/creme only).
;; ===========================================================================
(define-library (creme google gmail)
  (export gmail-message gmail-thread gmail-search-threads gmail-thread-ids gmail-search-messages
          gmail-history gmail-history-data gmail-history-expired? gmail-history-id gmail-labels
          gmail-headers gmail-header gmail-parts gmail-part-bytes gmail-part-text gmail-body gmail-find-part
          gmail-reaction gmail-reaction-type gmail-history-changes gmail-web-url
          gmail-send gmail-forward gmail-send-raw gmail-sent-ids gmail-reaction-mail
          gmail-mark-read gmail-archive-thread gmail-modify-thread gmail-ensure-label gmail-download
          gmail-error? gmail-error-kind)
  (import (scheme base) (scheme char) (scheme file)
          (creme data) (creme string) (creme regex) (creme extra) (creme digest) (creme mime) (creme mail)
          (creme file) (creme tempfile) (creme path) (only (creme html) text->html html->text) (only (creme uri) uri-percent-encode)
          (creme google gog) (creme google api))
  (begin
    ;; ---- reading gog's JSON ---------------------------------------------------

    (define (text? x) (and (string? x) (not (string=? x ""))))
    (define (first-text . xs) (any (lambda (x) (and (text? x) x)) xs))
    (define (items x . keys) (let ((v (apply ref x keys))) (if (list? v) v '())))
    (define (field x . keys) (let ((v (apply ref x keys))) (if (string? v) v "")))

    ;; an id or count gog writes as a number or as a string of one
    (define (id-text x) (cond ((string? x) x) ((exact-integer? x) (number->string x)) (else #f)))
    (define (integer-of x)
      (let ((n (if (string? x) (string->number (string-trim x)) x)))
        (and (exact-integer? n) n)))

    (define (json-object? x) (and (pair? x) (pair? (car x)) (symbol? (caar x))))

    (define (first-where ok? xs) (cond ((null? xs) #f) ((ok? (car xs)) (car xs)) (else (first-where ok? (cdr xs)))))

    ;; the list in an answer: {key: [...]}, or the answer when it is a list
    (define (answer-list data key)
      (cond ((json-object? data) (items data key)) ((list? data) data) (else '())))

    ;; a message or its payload -> the payload
    (define (payload-of m) (if (ref m 'payload) (ref m 'payload) m))

    ;; ---- gog or Google's REST API ---------------------------------------------
    ;; The first argument of the reading and writing procedures is a gog handle (make-gog) or a REST handle
    ;; (make-google-api): the same calls, the same answers. REST needs a token with the Gmail scopes.

    (define (gmail-error? e) (or (gog-error? e) (google-error? e)))
    (define (gmail-error-kind e) (if (google-error? e) (google-error-kind e) (gog-error-kind e)))

    (define (api-base api) (string-append (or (google-api-base api) "https://gmail.googleapis.com") "/gmail/v1/users/me"))
    (define read-scopes '("https://www.googleapis.com/auth/gmail.readonly"))
    (define modify-scopes '("https://www.googleapis.com/auth/gmail.modify"))
    (define (api-url api . parts) (apply string-append (api-base api) parts))
    (define (num n) (number->string n))
    (define (handle-timeout h) (if (google-api? h) (google-api-timeout h) (gog-timeout h)))

    ;; ---- reading --------------------------------------------------------------

    (define (gmail-message gog id . opts)
      (if (google-api? gog)
          (google-get gog (api-url gog "/messages/" (uri-percent-encode id)) 'scopes read-scopes
                      'query `(("format" . ,(option-ref opts 'format "full"))))
          (gog-read gog (list "gmail" "raw" id "--format" (option-ref opts 'format "full")) 'json #f)))

    (define (gmail-thread gog id)
      (let* ((data (if (google-api? gog)
                       (google-get gog (api-url gog "/threads/" (uri-percent-encode id)) 'scopes read-scopes
                                   'query '(("format" . "full")))
                       (gog-read gog (list "gmail" "thread" "get" id "--full"))))
             (messages (cond ((list? (ref data 'thread 'messages)) (ref data 'thread 'messages))
                             ((json-object? data) (ref data 'messages))
                             (else data))))
        (if (list? messages) (filter (lambda (m) (text? (ref m 'id))) messages) '())))

    (define (gmail-search-threads gog query . opts)
      (let* ((max (option-ref opts 'max 100))
             (page (option-ref opts 'page #f))
             (data (if (google-api? gog)
                       (google-get gog (api-url gog "/threads") 'scopes read-scopes
                                   'query `(("q" . ,query) ("maxResults" . ,(num (min max 500))) ("pageToken" . ,page)))
                       (gog-read gog (append (list "gmail" "search" query "--max" (number->string max))
                                             (if page (list "--page" page) '()))))))
        (values (filter-map (lambda (t) (first-text (ref t 'id))) (items data 'threads))
                (first-text (ref data 'nextPageToken)))))

    (define (gmail-thread-ids gog query . opts)
      (let ((limit (option-ref opts 'max 200)))
        (let loop ((ids '()) (page #f))
          (if (>= (length ids) limit)
              (take ids limit)
              (let-values (((found next) (gmail-search-threads gog query 'max (min 500 (- limit (length ids))) 'page page)))
                (let ((ids (delete-duplicates (append ids found))))
                  (if (or (not next) (null? found))
                      (take ids (min limit (length ids)))
                      (loop ids next))))))))

    (define (gmail-search-messages gog query . opts)
      (if (google-api? gog)
          (rest-search-messages gog query opts)
          (gog-search-messages gog query opts)))

    (define (gog-search-messages gog query opts)
      (let* ((all? (option-ref opts 'all #f))
             (headers (option-ref opts 'headers #f))
             (data (gog-read gog (append (list "gmail" "messages" "search" query
                                               "--max" (number->string (option-ref opts 'max 20)))
                                         (if (option-ref opts 'recipients #f) '("--include-recipients") '())
                                         (if (option-ref opts 'body #f) '("--include-body" "--sanitize-content") '())
                                         (if headers (list "--headers" headers) '())
                                         (if all? '("--all") '()))
                             'timeout (option-ref opts 'timeout (if all? 600 (gog-timeout gog))))))
        (values (answer-list data 'messages)
                (and (json-object? data) (or (text? (ref data 'nextPageToken)) (eq? (ref data 'has_more) #t))))))

    ;; REST: the list gives id and threadId; with 'body, 'headers or 'recipients each message is read and given
    ;; in gog's short form (id threadId from to cc subject date labels, text, headers as an alist)
    (define (rest-search-messages api query opts)
      (let* ((all? (option-ref opts 'all #f))
             (limit (option-ref opts 'max 20))
             (size (min 500 (if all? 500 limit))))
        (let loop ((found '()) (page #f))
          (let* ((data (google-get api (api-url api "/messages") 'scopes read-scopes
                                   'query `(("q" . ,query) ("maxResults" . ,(num size)) ("pageToken" . ,page))))
                 (batch (items data 'messages))
                 (found (append found batch))
                 (next (first-text (ref data 'nextPageToken))))
            (if (and all? next (pair? batch))
                (loop found next)
                (let ((cut (if (and (not all?) (> (length found) limit)) (take found limit) found))
                      (detail? (or (option-ref opts 'body #f) (option-ref opts 'headers #f) (option-ref opts 'recipients #f))))
                  (values (if detail? (map (lambda (m) (short-form api m opts)) cut) cut)
                          (and next (not all?) #t))))))))

    (define (short-form api m opts)
      (let* ((body? (option-ref opts 'body #f))
             (full (gmail-message api (ref m 'id) 'format (if body? "full" "metadata")))
             (wanted (let ((h (option-ref opts 'headers #f))) (if h (map string-downcase (regexp-split (regexp ",\\s*") h)) '()))))
        `((id . ,(ref full 'id)) (threadId . ,(ref full 'threadId))
          (from . ,(or (gmail-header full "from") "")) (subject . ,(or (gmail-header full "subject") ""))
          (date . ,(or (gmail-header full "date") ""))
          ,@(if (option-ref opts 'recipients #f)
                `((to . ,(or (gmail-header full "to") "")) (cc . ,(or (gmail-header full "cc") "")))
                '())
          (labels . ,(items full 'labelIds))
          ,@(if (pair? wanted)
                `((headers . ,(filter (lambda (h) (member (car h) wanted)) (gmail-headers full))))
                '())
          ,@(if body? `((body . ,(let-values (((text html files) (gmail-body full))) (or text "")))) '()))))

    (define (gmail-history-data gog since . opts)
      (if (google-api? gog)
          (rest-history gog since (option-ref opts 'max 500))
          (gog-read gog (list "gmail" "history" "--since" since "--max" (number->string (option-ref opts 'max 500)) "--all")
                    'exact (option-ref opts 'exact #f))))

    (define (gmail-history gog since . opts)
      (apply gmail-history-changes (apply gmail-history-data gog since opts) opts))

    ;; every page of history since an id, as one answer: ((history . records) (historyId . newest))
    (define (rest-history api since max)
      (let loop ((records '()) (page #f) (newest #f))
        (let* ((data (google-get api (api-url api "/history") 'scopes read-scopes
                                 'query `(("startHistoryId" . ,since) ("maxResults" . ,(num (min max 500)))
                                          ("pageToken" . ,page))))
               (records (append records (items data 'history)))
               (next (first-text (ref data 'nextPageToken)))
               (newest (or (id-text (ref data 'historyId)) newest)))
          (if next
              (loop records next newest)
              `((history . ,records) ,@(if newest `((historyId . ,newest)) '()))))))

    (define (gmail-history-expired? e)
      (and (gmail-error? e)
           (let ((low (string-downcase (error-object-message e))))
             (or (eq? (gmail-error-kind e) 'not-found)
                 (string-contains? low "notfound")
                 (and (string-contains? low "invalid") (string-contains? low "history"))))))

    (define (gmail-history-id gog . message-id)
      (let ((id (or (and (pair? message-id) (first-text (car message-id)))
                    (let-values (((found more?) (gmail-search-messages gog "in:anywhere" 'max 1)))
                      (and (pair? found) (first-text (ref (car found) 'id)))))))
        (and id (id-text (ref (gmail-message gog id 'format "minimal") 'historyId)))))

    (define (gmail-labels gog . opts)
      (answer-list (if (google-api? gog)
                       (google-get gog (api-url gog "/labels") 'scopes read-scopes)
                       (gog-read gog '("gmail" "labels" "list" "--results-only") 'timeout (write-timeout gog opts)))
                   'labels))

    ;; ---- a message's parts ----------------------------------------------------

    (define (gmail-headers m)
      (map (lambda (h) (cons (string-downcase (field h 'name)) (field h 'value))) (items (payload-of m) 'headers)))

    (define (gmail-header m name)
      (let ((hit (assoc (string-downcase name) (gmail-headers m)))) (and hit (cdr hit))))

    (define (gmail-parts m)
      (reverse (let visit ((part (payload-of m)) (acc '()))
                 (let loop ((children (items part 'parts)) (acc (cons part acc)))
                   (if (null? children) acc (loop (cdr children) (visit (car children) acc)))))))

    (define (gmail-part-bytes part)
      (let ((data (ref part 'body 'data)))
        (if (text? data) (base64-decode-bytes data) (bytevector))))

    (define charset-rx (regexp "(?i)charset=\"?([\\p{L}\\p{N}_.-]+)\"?"))

    (define (part-charset part)
      (let loop ((hs (gmail-headers part)))
        (cond ((null? hs) "utf-8")
              ((string=? (caar hs) "content-type")
               (let ((m (regexp-search charset-rx (cdar hs))))
                 (if m (cadr m) (loop (cdr hs)))))
              (else (loop (cdr hs))))))

    ;; the bytes in a charset, UTF-8 for one iconv does not know; a byte-order mark dropped
    (define (gmail-part-text part)
      (let* ((raw (gmail-part-bytes part))
             (text (guard (e ((mime-error? e) (utf8-decode raw))) (charset-decode raw (part-charset part)))))
        (if (and (> (string-length text) 0) (char=? (string-ref text 0) (integer->char #xfeff)))
            (substring text 1 (string-length text))
            text)))

    (define (part-size part) (or (integer-of (ref part 'body 'size)) 0))

    (define angle-brackets (regexp "^[\\s<>]+|[\\s<>]+\\z"))

    (define (gmail-body m)
      (let ((text #f) (html #f) (files '()))
        (let visit ((part (payload-of m)))
          (let ((mime (string-downcase (field part 'mimeType)))
                (filename (field part 'filename))
                (attachment (field part 'body 'attachmentId)))
            (if (or (text? filename) (text? attachment))
                (let ((disposition (string-downcase (or (gmail-header part "content-disposition") "")))
                      (content-id (regexp-replace-all angle-brackets "" (or (gmail-header part "content-id") "")))
                      (part-id (field part 'partId)))
                  (set! files
                        (cons (append `((id . ,(first-text part-id attachment filename))
                                        (filename . ,(or (first-text filename) "attachment"))
                                        (mime . ,(or (first-text mime) "application/octet-stream"))
                                        (size . ,(part-size part))
                                        (inline . ,(or (string-prefix? disposition "inline") (text? content-id))))
                                      (if (text? part-id) `((part . ,part-id)) '())
                                      (if (text? attachment) `((attachment . ,attachment)) '())
                                      (if (text? content-id) `((content-id . ,content-id)) '()))
                              files)))
                (begin
                  (cond ((and (string=? mime "text/plain") (not text)) (set! text (gmail-part-text part)))
                        ((and (string=? mime "text/html") (not html)) (set! html (gmail-part-text part))))
                  (for-each visit (items part 'parts))))))
        (values (or text "") (or html "") (reverse files))))

    (define (gmail-find-part m . opts)
      (let ((part-id (option-ref opts 'part #f))
            (filename (option-ref opts 'filename #f))
            (size (option-ref opts 'size #f))
            (parts (gmail-parts m)))
        (or (and (text? part-id) (first-where (lambda (p) (equal? (ref p 'partId) part-id)) parts))
            (and (text? filename)
                 (first-where (lambda (p) (and (equal? (ref p 'filename) filename) (or (not (number? size)) (= (part-size p) size))))
                       parts)))))

    (define gmail-reaction-type "text/vnd.google.email-reaction+json")

    ;; the first reaction part's emoji (1 to 64 characters, trimmed); a reaction part that is no JSON ends the search
    (define (gmail-reaction m)
      (call-with-current-continuation
        (lambda (return)
          (let visit ((part (payload-of m)))
            (when (string=? (string-downcase (field part 'mimeType)) gmail-reaction-type)
              (let ((data (guard (e (#t (return #f)))
                            (let ((t (gmail-part-text part))) (json->data (if (string=? t "") "{}" t))))))
                (let ((emoji (and (string? (ref data 'emoji)) (string-trim (ref data 'emoji)))))
                  (when (and emoji (< 0 (string-length emoji) 65)) (return emoji)))))
            (for-each visit (items part 'parts)))
          #f)))

    (define (any-in? xs set) (any (lambda (x) (member x set)) xs))

    (define (gmail-history-changes data . opts)
      (let ((skip (option-ref opts 'skip-labels '("DRAFT" "SPAM" "TRASH" "CHAT")))
            (keep (option-ref opts 'keep-labels '("INBOX" "SENT")))
            (records (cond ((json-object? data) (items data 'history)) ((list? data) data) (else '())))
            (newest (id-text (ref data 'historyId)))
            (added '())
            (changes '()))
        (define (newer? a b)
          (let ((x (integer-of a)) (y (and b (integer-of b)))) (and x (or (not y) (> x y)))))
        (define (add! id) (unless (member id added) (set! added (cons id added))))
        (define (change! c) (set! changes (cons c changes)))
        (when (json-object? data)
          (for-each (lambda (m) (let ((id (if (string? m) m (ref m 'id)))) (when (text? id) (add! id))))
                    (items data 'messages)))
        (for-each
          (lambda (rec)
            (let ((id (id-text (ref rec 'id))))
              (when (and id (newer? id newest)) (set! newest id)))
            (for-each (lambda (a)
                        (let ((id (ref a 'message 'id)) (labels (items a 'message 'labelIds)))
                          (when (and (text? id) (not (any-in? labels skip)) (or (null? labels) (any-in? labels keep)))
                            (add! id))))
                      (items rec 'messagesAdded))
            (for-each (lambda (key unread)
                        (for-each (lambda (c)
                                    (let ((id (ref c 'message 'id)))
                                      (when (and (member "UNREAD" (items c 'labelIds)) (text? id))
                                        (change! `((message . ,id) (unread . ,unread))))))
                                  (items rec key)))
                      '(labelsAdded labelsRemoved) '(#t #f))
            (for-each (lambda (d)
                        (let ((id (ref d 'message 'id)))
                          (when (text? id) (change! `((message . ,id) (deleted . #t))))))
                      (items rec 'messagesDeleted)))
          (if (json-object? data) records (filter json-object? records)))
        (values (reverse added) (reverse changes) newest)))

    (define (gmail-web-url id . opts)
      (let ((account (option-ref opts 'account #f)))
        (string-append (if account
                           (string-append "https://mail.google.com/mail/?authuser=" account)
                           (string-append "https://mail.google.com/mail/u/"
                                          (let ((u (option-ref opts 'user 0))) (if (string? u) u (number->string u)))
                                          "/"))
                       "#all/" id)))

    ;; ---- writing --------------------------------------------------------------

    (define (write-utf8 path text)
      (let ((port (open-binary-output-file path)))
        (write-bytevector (if (string? text) (string->utf8 text) text) port)
        (close-port port)))

    ;; (proc dir) with a fresh directory, removed after it whatever happens
    (define (with-scratch proc)
      (let* ((dir (make-temp-directory "gmail"))
             (done (lambda () (guard (e (#t #f)) (delete-tree dir))))
             (result (guard (e (#t (done) (raise e))) (proc dir))))
        (done)
        result))

    (define (joined xs) (string-join xs ","))
    (define (write-timeout gog opts) (option-ref opts 'timeout (handle-timeout gog)))
    (define (listed x) (cond ((list? x) x) ((string? x) (list x)) (else '())))

    (define (common-args opts)
      (let ((cc (listed (option-ref opts 'cc '())))
            (bcc (listed (option-ref opts 'bcc '())))
            (from (option-ref opts 'from #f))
            (sig-file (option-ref opts 'signature-file #f)))
        (append (if from (list "--from" from) '())
                (cond (sig-file (list "--signature-file" sig-file)) ((option-ref opts 'signature #f) '("--signature")) (else '()))
                (if (pair? cc) (list "--cc" (joined cc)) '())
                (if (pair? bcc) (list "--bcc" (joined bcc)) '())
                (append-map (lambda (p) (list "--attach" p)) (listed (option-ref opts 'attach '()))))))

    (define (send-files opts dir)
      (let ((text (or (option-ref opts 'text #f) (error "gmail-send: 'text is needed")))
            (plain (path-join dir "body.txt"))
            (rich (path-join dir "body.html")))
        (write-utf8 plain text)
        (write-utf8 rich (or (option-ref opts 'html #f) (text->html text)))
        (values plain rich)))

    (define (gmail-send gog . opts)
      (if (google-api? gog)
          (rest-send gog opts #f)
          (gog-send gog opts)))

    (define (gog-send gog opts)
      (with-scratch
        (lambda (dir)
          (let-values (((plain rich) (send-files opts dir)))
            (let ((to (listed (option-ref opts 'to '())))
                  (reply-to (option-ref opts 'reply-to #f))
                  (subject (option-ref opts 'subject #f))
                  (thread (option-ref opts 'thread #f)))
              (gog-write gog (append (list "gmail" "send" "--body-file" plain "--body-html-file" rich)
                                     (if reply-to (list "--reply-to-message-id" reply-to) '())
                                     (if (and (option-ref opts 'reply-all #f) (null? to)) '("--reply-all") '())
                                     (if (pair? to) (list "--to" (joined to)) '())
                                     (if subject (list "--subject" subject) '())
                                     (if thread (list "--thread-id" thread) '())
                                     (common-args opts))
                         'allow "gmail.send" 'gmail-send #t 'timeout (write-timeout gog opts)))))))

    (define (gmail-forward gog message-id . opts)
      (let ((to (listed (option-ref opts 'to '()))))
        (when (null? to) (error "gmail-forward: 'to is needed" message-id))
        (if (google-api? gog)
            (rest-send gog opts message-id)
            (gog-forward gog message-id opts to))))

    (define (gog-forward gog message-id opts to)
      (begin
        (with-scratch
          (lambda (dir)
            (let-values (((plain rich) (send-files opts dir)))
              (gog-write gog (append (list "gmail" "forward" message-id "--to" (joined to)
                                           "--note-file" plain "--note-html-file" rich)
                                     (common-args opts))
                         'allow "gmail.forward" 'gmail-send #t 'timeout (write-timeout gog opts)))))))

    (define (gmail-send-raw gog mail . opts)
      (let ((thread (option-ref opts 'thread #f)))
        (if (google-api? gog)
            (rest-post-raw gog mail thread)
            (gog-send-raw gog mail thread opts))))

    (define (gog-send-raw gog mail thread opts)
      (begin
        (with-scratch
          (lambda (dir)
            (let ((path (path-join dir "mail.eml")))
              (write-utf8 path mail)
              (gog-write gog (append (list "gmail" "send" "--raw-file" path) (if thread (list "--thread-id" thread) '()))
                         'allow "gmail.send" 'gmail-send #t 'timeout (write-timeout gog opts)))))))

    (define (gmail-sent-ids answer)
      (values (first-text (id-text (ref answer 'id)) (id-text (ref answer 'messageId)) (id-text (ref answer 'message 'id)))
              (first-text (id-text (ref answer 'threadId)) (id-text (ref answer 'message 'threadId)))))

    (define re-prefix (regexp "^(?i)re:"))
    (define domain-rx (regexp "@([^@\\s>]+)$"))
    (define spaces (regexp "\\s+"))

    ;; a header value: folded line breaks (a space or tab after) unfolded; any other line break is refused, so a
    ;; value cannot start a header of its own
    (define folded-break (regexp "\\r?\\n(?=[ \\t])"))
    (define (header-value who value)
      (let ((v (regexp-replace-all folded-break "" value)))
        (when (or (string-index-of v "\n") (string-index-of v "\r"))
          (error (string-append "gmail-reaction-mail: a line break in " who) value))
        v))

    (define (gmail-reaction-mail . opts)
      (let* ((from (header-value "From" (or (option-ref opts 'from #f) (error "gmail-reaction-mail: 'from is needed"))))
             (to (map (lambda (a) (header-value "To" a)) (listed (option-ref opts 'to '()))))
             (cc (map (lambda (a) (header-value "Cc" a)) (listed (option-ref opts 'cc '()))))
             (target (header-value "In-Reply-To" (or (option-ref opts 'in-reply-to #f)
                                                     (error "gmail-reaction-mail: 'in-reply-to is needed"))))
             (emoji (header-value "the emoji" (or (option-ref opts 'emoji #f) (error "gmail-reaction-mail: 'emoji is needed"))))
             (subject (string-trim (header-value "Subject" (or (option-ref opts 'subject #f) ""))))
             (references (regexp-split spaces (string-trim (or (option-ref opts 'references #f) ""))))
             (address (cdr (parse-address from)))
             (domain (let ((m (regexp-search domain-rx address))) (if m (cadr m) "localhost"))))
        (alternative-message
          (string-append
            (address-header-folded "From" (parse-addresses (list from)))
            (if (pair? to) (address-header-folded "To" (parse-addresses to)) "")
            (if (pair? cc) (address-header-folded "Cc" (parse-addresses cc)) "")
            (unstructured-header-folded "Subject" (cond ((regexp-search re-prefix subject) subject)
                                                        ((string=? subject "") "Re:")
                                                        (else (string-append "Re: " subject))))
            (msgid-header-folded "In-Reply-To" (list target))
            (msgid-header-folded "References" (append (filter text? references)
                                                       (if (member target references) '() (list target))))
            "Date: " (mail-date) "\n"
            "Message-ID: " (make-message-id domain) "\n")
          `(("plain" . ,(string-append "Reacted with " emoji))
            ("vnd.google.email-reaction+json" . ,(data->json `((emoji . ,emoji) (version . 1))))
            ("html" . ,(string-append "<p>Reacted with " (text->html-escape emoji) "</p>"))))))

    (define (text->html-escape s)
      (string-translate s '((#\& . "&amp;") (#\< . "&lt;") (#\> . "&gt;") (#\" . "&quot;") (#\' . "&#x27;"))))

    (define (gmail-mark-read gog ids . opts)
      (when (pair? ids)
        (if (google-api? gog)
            (for-each (lambda (chunk)
                        (google-post gog (api-url gog "/messages/batchModify") 'scopes modify-scopes
                                     'json `((ids . ,chunk) (removeLabelIds "UNREAD"))))
                      (chunks ids 1000))
            (gog-write gog (append '("gmail" "mark-read") ids) 'allow "gmail.mark-read" 'timeout (write-timeout gog opts)))))

    (define (chunks xs n)
      (if (<= (length xs) n) (list xs) (cons (take xs n) (chunks (drop xs n) n))))

    (define (gmail-archive-thread gog thread . opts)
      (if (google-api? gog)
          (rest-modify-thread gog thread '() '("INBOX"))
          (gog-write gog (list "gmail" "archive" "--thread" thread) 'allow "gmail.archive" 'timeout (write-timeout gog opts))))

    (define (rest-modify-thread api thread add remove)
      (google-post api (api-url api "/threads/" (uri-percent-encode thread) "/modify") 'scopes modify-scopes
                   'json `((addLabelIds . ,(label-ids api add)) (removeLabelIds . ,(label-ids api remove)))))

    ;; label names as ids: system labels are their own ids, the others are looked up by name
    (define (label-ids api names)
      (let ((known #f))
        (map (lambda (name)
               (cond ((regexp-matches? (regexp "^[A-Z_]+$") name) name)
                     (else
                      (unless known (set! known (gmail-labels api)))
                      (let ((found (first-where (lambda (l) (equal? (ref l 'name) name)) known)))
                        (or (and found (ref found 'id))
                            (google-fail 'not-found 404 #f "" (string-append "no label named " name)))))))
             names)))

    (define (gmail-modify-thread gog thread . opts)
      (let ((add (listed (option-ref opts 'add '()))) (remove (listed (option-ref opts 'remove '()))))
        (if (google-api? gog)
            (rest-modify-thread gog thread add remove)
            (gog-write gog (append (list "gmail" "thread" "modify" thread)
                                   (if (pair? remove) (list "--remove" (joined remove)) '())
                                   (if (pair? add) (list "--add" (joined add)) '()))
                       'allow "gmail.thread.modify" 'timeout (write-timeout gog opts)))))

    (define (gmail-ensure-label gog name . opts)
      (if (member name (map (lambda (l) (ref l 'name)) (gmail-labels gog))) ; a read: the handle's timeout
          #f
          (begin (if (google-api? gog)
                     (google-post gog (api-url gog "/labels") 'scopes modify-scopes
                                  'json `((name . ,name) (labelListVisibility . "labelShow") (messageListVisibility . "show")))
                     (gog-write gog (list "gmail" "labels" "create" name) 'allow "gmail.labels.create"
                                'timeout (write-timeout gog opts)))
                 #t)))

    (define (gmail-download gog message-id attachment-id path . opts)
      (if (google-api? gog)
          (let* ((data (google-get gog (api-url gog "/messages/" (uri-percent-encode message-id) "/attachments/"
                                                (uri-percent-encode attachment-id))
                                   'scopes read-scopes))
                 (bytes (if (text? (ref data 'data)) (base64-decode-bytes (ref data 'data)) (bytevector)))
                 (limit (option-ref opts 'max-bytes #f)))
            (when (and limit (> (bytevector-length bytes) limit))
              (google-fail 'too-large #f #f "" "the attachment is larger than allowed"))
            (write-utf8 path bytes))
          (apply gog-download gog (list "gmail" "attachment" message-id attachment-id "--out" path) path opts)))

    ;; ---- sending by REST --------------------------------------------------------

    (define (base64url bv)
      (string-translate (base64-encode-bytes bv) '((#\+ . "-") (#\/ . "_") (#\= . ""))))

    (define (rest-post-raw api mail thread)
      (google-post api (api-url api "/messages/send") 'scopes modify-scopes
                   'json `((raw . ,(base64url (if (string? mail) (string->utf8 mail) mail)))
                           ,@(if thread `((threadId . ,thread)) '()))))

    (define (read-file-bytes path)
      (let* ((port (open-binary-input-file path))
             (bytes (let loop ((chunks '()))
                      (let ((b (read-bytevector 65536 port)))
                        (if (eof-object? b) (apply bytevector-append (reverse chunks)) (loop (cons b chunks)))))))
        (close-port port)
        bytes))

    (define mime-types
      '(("pdf" . "application/pdf") ("txt" . "text/plain") ("html" . "text/html") ("htm" . "text/html")
        ("csv" . "text/csv") ("json" . "application/json") ("png" . "image/png") ("jpg" . "image/jpeg")
        ("jpeg" . "image/jpeg") ("gif" . "image/gif") ("zip" . "application/zip") ("ics" . "text/calendar")
        ("doc" . "application/msword") ("xls" . "application/vnd.ms-excel")
        ("docx" . "application/vnd.openxmlformats-officedocument.wordprocessingml.document")
        ("xlsx" . "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")))

    (define (file-name-of path)
      (let loop ((i (- (string-length path) 1)))
        (cond ((< i 0) path) ((char=? (string-ref path i) #\/) (substring path (+ i 1) (string-length path))) (else (loop (- i 1))))))

    (define (content-type-of name)
      (let loop ((i (- (string-length name) 1)))
        (cond ((< i 0) "application/octet-stream")
              ((char=? (string-ref name i) #\.)
               (let ((hit (assoc (string-downcase (substring name (+ i 1) (string-length name))) mime-types)))
                 (if hit (cdr hit) "application/octet-stream")))
              (else (loop (- i 1))))))

    (define (ascii? s) (every (lambda (c) (< (char->integer c) 128)) (string->list s)))

    (define (attachment-part path)
      (let* ((name (file-name-of path))
             (quoted (string-translate name '((#\" . "\\\"") (#\\ . "\\\\"))))
             (b64 (base64-encode-bytes (read-file-bytes path)))
             (wrapped (let loop ((i 0) (out '()))
                        (if (>= i (string-length b64))
                            (string-join (reverse out) "\n")
                            (loop (+ i 76) (cons (substring b64 i (min (string-length b64) (+ i 76))) out))))))
        (string-append "Content-Type: " (content-type-of name) "\n"
                       "Content-Disposition: attachment; "
                       (if (ascii? name)
                           (string-append "filename=\"" quoted "\"")
                           (string-append "filename*=utf-8''" (uri-percent-encode name)))
                       "\nContent-Transfer-Encoding: base64\n\n" wrapped "\n")))

    ;; headers + text and HTML (+ files) -> the mail
    (define (compose headers plain html files)
      (if (null? files)
          (alternative-message headers plain html)
          (let* ((alt (alternative-message "" plain html))
                 (inner (substring alt (string-length "MIME-Version: 1.0\n") (string-length alt)))
                 (boundary (make-boundary)))
            (string-append headers "MIME-Version: 1.0\nContent-Type: multipart/mixed; boundary=\"" boundary "\"\n\n"
                           "--" boundary "\n" inner "\n"
                           (apply string-append (map (lambda (f) (string-append "--" boundary "\n" (attachment-part f))) files))
                           "--" boundary "--\n"))))

    ;; parse-addresses gives one empty address for none: dropped here
    (define (address-list xs)
      (if (null? xs) '() (filter (lambda (a) (text? (cdr a))) (parse-addresses xs))))
    (define (address-key a) (string-downcase (cdr a)))
    (define (addresses-of . values)
      (address-list (filter text? values)))
    (define (without-own own addresses)
      (filter (lambda (a) (not (equal? (address-key a) own))) addresses))
    (define (distinct-addresses addresses)
      (let loop ((xs addresses) (seen '()) (out '()))
        (cond ((null? xs) (reverse out))
              ((member (address-key (car xs)) seen) (loop (cdr xs) seen out))
              (else (loop (cdr xs) (cons (address-key (car xs)) seen) (cons (car xs) out))))))

    (define (read-text-file path)
      (utf8-decode (read-file-bytes path)))

    (define html-rx (regexp "<[a-zA-Z/!]"))
    (define sig-delimiter-rx (regexp "^\\s*--[ \\t]*(\\r?\\n|$)\\s*"))

    ;; the signature: (values plain html), or #f #f. 'signature-file is a text or HTML file; 'signature #t asks
    ;; Gmail for the send-as address's own (that needs the gmail.settings.basic scope)
    (define (signature-of api opts from-address)
      (let ((file (option-ref opts 'signature-file #f)))
        (cond (file (let ((text (read-text-file file)))
                      (if (regexp-search html-rx text)
                          (values (html->text text) text)
                          (values text (text->html text)))))
              ((option-ref opts 'signature #f)
               (let ((html (ref (google-get api (api-url api "/settings/sendAs/" (uri-percent-encode from-address))
                                            'scopes '("https://www.googleapis.com/auth/gmail.settings.basic"))
                                'signature)))
                 (if (text? html) (values (html->text html) html) (values #f #f))))
              (else (values #f #f)))))

    (define (rest-send api opts forward-of)
      (let* ((text (or (option-ref opts 'text #f) (error "gmail-send: 'text is needed")))
             (profile (and (not (option-ref opts 'from #f))
                           (google-get api (api-url api "/profile") 'scopes read-scopes)))
             (from (or (option-ref opts 'from #f) (ref profile 'emailAddress)))
             (own (string-downcase (cdr (parse-address from))))
             (reply-id (option-ref opts 'reply-to #f))
             (original (let ((id (or forward-of reply-id)))
                         (and id (gmail-message api id 'format "metadata"))))
             (orig-from (and original (gmail-header original "from")))
             (reply-target (and original (or (gmail-header original "reply-to") orig-from)))
             (explicit-to (listed (option-ref opts 'to '())))
             (reply-all? (and reply-id (option-ref opts 'reply-all #f) (null? explicit-to)))
             (to (distinct-addresses
                   (without-own own
                     (cond ((pair? explicit-to) (address-list explicit-to))
                           ((and reply-id reply-target) (addresses-of reply-target))
                           (else '())))))
             (cc (distinct-addresses
                   (append (if reply-all?
                               (without-own own (addresses-of (gmail-header original "to") (gmail-header original "cc")))
                               '())
                           (address-list (listed (option-ref opts 'cc '()))))))
             (cc (filter (lambda (a) (not (member (address-key a) (map address-key to)))) cc))
             (bcc (address-list (listed (option-ref opts 'bcc '()))))
             (orig-subject (and original (or (gmail-header original "subject") "")))
             (subject (or (option-ref opts 'subject #f)
                          (and original
                               (if forward-of
                                   (if (regexp-search (regexp "^(?i)fwd?:") orig-subject) orig-subject (string-append "Fwd: " orig-subject))
                                   (if (regexp-search re-prefix orig-subject) orig-subject (string-append "Re: " orig-subject))))
                          ""))
             (msgid (and original (gmail-header original "message-id")))
             (references (and original (gmail-header original "references")))
             (domain (let ((m (regexp-search domain-rx (cdr (parse-address from))))) (if m (cadr m) "localhost")))
             (thread (or (option-ref opts 'thread #f) (and reply-id original (ref original 'threadId)))))
        (when (null? to) (error "gmail-send: nobody to send to ('to is needed)"))
        (let-values (((sig-plain sig-html) (signature-of api opts own)))
          (let* ((note-plain (if forward-of
                                 (string-append text "\n\n---------- Forwarded message ---------\nFrom: " (or orig-from "")
                                                "\nDate: " (or (gmail-header original "date") "")
                                                "\nSubject: " orig-subject "\nTo: " (or (gmail-header original "to") "") "\n\n"
                                                (let-values (((t h f) (gmail-body (gmail-message api forward-of)))) (or t "")))
                                 text))
                 ;; a signature copied from Gmail already starts with its own "-- " line: add ours only when it does not
                 (sig-own? (and sig-plain (regexp-search sig-delimiter-rx sig-plain) #t))
                 (plain (cond ((not sig-plain) note-plain)
                              (sig-own? (string-append note-plain "\n\n-- \n" (regexp-replace sig-delimiter-rx "" sig-plain)))
                              (else (string-append note-plain "\n\n-- \n" sig-plain))))
                 (body-html (or (option-ref opts 'html #f) (text->html note-plain)))
                 (html (cond ((not sig-html) body-html)
                             (sig-own? (string-append body-html "<br>" sig-html))
                             (else (string-append body-html "<br><div>-- <br>" sig-html "</div>"))))
                 (headers (string-append
                            (address-header-folded "From" (address-list (list from)))
                            (address-header-folded "To" to)
                            (if (pair? cc) (address-header-folded "Cc" cc) "")
                            (if (pair? bcc) (address-header-folded "Bcc" bcc) "")
                            (unstructured-header-folded "Subject" subject)
                            (if (and msgid (not forward-of)) (msgid-header-folded "In-Reply-To" (list msgid)) "")
                            (if (and msgid (not forward-of))
                                (msgid-header-folded "References" (append (if references (regexp-split spaces (string-trim references)) '())
                                                                          (list msgid)))
                                "")
                            "Date: " (mail-date) "\n"
                            "Message-ID: " (make-message-id domain) "\n")))
            (rest-post-raw api (compose headers plain html (listed (option-ref opts 'attach '()))) thread)))))))
