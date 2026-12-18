;; ===========================================================================
;; (creme google chat): Google Chat through gog (see (creme google gog)):
;; spaces, messages, members and reactions as data, sending, reacting and
;; downloading files, and the names Chat gives each of them.
;;
;; Messages, members and reactions are the Chat API's objects (name,
;; sender, createTime, text, thread, attachment, annotations,
;; emojiReactionSummaries ...), except chat-messages, which gives gog's own
;; listing. Reads raise gog errors (gog-error?, gog-error-kind).
;;
;; Spaces:
;;   (chat-spaces gog ['max 100] ['page token] ['raw #t])
;;       (values spaces next-page): one page of the spaces you are in, as
;;       chat-space reads them ('raw #t: as gog wrote them, those
;;       chat-space can read)
;;   (chat-all-spaces gog ['pages 20] ['raw #t])
;;       every space, page after page; a full page without a next-page
;;       token is read again with gog's --all
;;   (chat-space raw)
;;       a space as gog or the API writes one -> ((name . "spaces/…")
;;       (display-name . text-or-#f) (type . "DM" | "GROUP_CHAT" | "SPACE")
;;       (members . n) (last-active . iso-text-or-#f)); #f for no space
;;   (chat-space-url space ['type "DM"] ['thread name])
;;       the space (or a thread of it) on chat.google.com
;; Messages:
;;   (chat-messages gog space ['max 100] ['page token])
;;       (values messages next-page): gog's listing, newest first
;;   (chat-messages-since gog space since ['thread name] ['max 500] ['deleted #t])
;;       the API's messages created after since (an ISO time), newest
;;       first, whole pages until there are max or more; 'deleted #t
;;       asks for deleted messages too (they carry a deleteTime)
;;   (chat-api gog method params)
;;       any read of the Chat API: gog api call chat v1 METHOD --params
;;       JSON (params an alist) -> its answer
;;   (chat-message-name m) (chat-message-thread m)
;;       a message's name (spaces/…/messages/…) and its thread's name, #f
;;       if none
;;   (chat-attachments m)
;;       its files: ((id . …) (filename . …) (mime . …) (ref . upload's
;;       resource name, or "drive:" id) (source . "upload" | "drive"))
;;   (chat-reaction-counts m)
;;       Chat's sums: ((emoji . e) (count . n)) for each emoji (a character,
;;       or a custom emoji's name)
;;   (chat-mentioned-users m)  the users its annotations mention
;;   (chat-meet-code m)        the code of a Meet call it links to, or #f
;; People:
;;   (chat-members gog space ['pages 10])
;;       the human members: ((id . "users/…") (name . display-or-email)
;;       (email . address-or-#f))
;;   (chat-mention who)        "<users/…>" for a user name or an address
;; Reactions:
;;   (chat-reactions gog message)       every reaction (user, emoji, name)
;;   (chat-react gog message emoji ['timeout s])  -> the reaction
;;   (chat-unreact gog reaction-name ['timeout s])
;; Writing:
;;   (chat-send gog space ['text t] ['thread name] ['attach paths] ['timeout s])
;;       posts a message (text, files or both) -> the message (gog's
;;       answer unwrapped, an empty object when it wraps {})
;;   (chat-download gog ref path ['max-bytes n] ['timeout s])
;;       a file of a message (an attachment's ref) to path
;; Names:
;;   (chat-space-name? s) (chat-thread-name? s) (chat-message-name? s)
;;   (chat-user-name? s)
;;   (chat-thread-space name)  the space of a thread name, #f if none
;;
;; Runs programs: not for sandboxed scripts (bin/creme only).
;; ===========================================================================
(define-library (creme google chat)
  (export chat-spaces chat-all-spaces chat-space chat-space-url
          chat-messages chat-messages-since chat-api chat-message-name chat-message-thread chat-attachments
          chat-reaction-counts chat-mentioned-users chat-meet-code
          chat-members chat-mention chat-reactions chat-react chat-unreact chat-send chat-download
          chat-space-name? chat-thread-name? chat-message-name? chat-user-name? chat-thread-space)
  (import (scheme base) (scheme char)
          (creme data) (creme string) (creme regex) (creme extra) (only (creme time) iso->us) (creme google gog))
  (begin
    (define (text? x) (and (string? x) (not (string=? x ""))))
    (define (first-text . xs) (any (lambda (x) (and (text? x) x)) xs))
    (define (object? x) (and (pair? x) (pair? (car x)) (symbol? (caar x))))
    (define (array x) (if (and (list? x) (not (object? x))) x '()))
    (define (whole x) (and (integer? x) (exact x)))

    ;; the objects of a listing: the answer itself when it is a list, else the list under key, items or results
    (define (listed data key)
      (cond ((and (list? data) (not (object? data))) (filter object? data))
            ((object? data)
             (let ((found (any (lambda (k) (let ((v (ref data k))) (and (list? v) (not (object? v)) v)))
                               (list key 'items 'results))))
               (if found (filter object? found) '())))
            (else '())))

    (define (next-page data)
      (and (object? data) (any (lambda (k) (first-text (ref data k))) '(nextPageToken next_page_token nextPage next))))

    ;; ---- names --------------------------------------------------------------

    ;; \\A and \\z: "$" would also match before a final newline
    (define space-rx (regexp "\\Aspaces/[A-Za-z0-9_-]+\\z"))
    (define thread-rx (regexp "\\A(spaces/[A-Za-z0-9_-]+)/threads/[A-Za-z0-9_-]+\\z"))
    (define message-rx (regexp "\\Aspaces/[^/\\s\\p{Z}]+/messages/[^/\\s\\p{Z}]+\\z"))
    (define user-rx (regexp "\\Ausers/[A-Za-z0-9._%+@-]+\\z"))

    (define (chat-space-name? s) (and (string? s) (regexp-matches? space-rx s)))
    (define (chat-thread-name? s) (and (string? s) (regexp-matches? thread-rx s)))
    (define (chat-message-name? s) (and (string? s) (regexp-matches? message-rx s)))
    (define (chat-user-name? s) (and (string? s) (regexp-matches? user-rx s)))
    (define (chat-thread-space s) (let ((m (and (string? s) (regexp-search thread-rx s)))) (and m (cadr m))))

    (define (chat-mention who)
      (let ((user (cond ((and (string? who) (string-prefix? who "users/")) who)
                        ((and (string? who) (string-contains? who "@")) (string-append "users/" who))
                        (else #f))))
        (unless (chat-user-name? user) (error "chat-mention: not a Chat user" who))
        (string-append "<" user ">")))

    ;; ---- spaces -------------------------------------------------------------

    (define active-keys '(lastActiveTime last_active_time lastActive last_active lastActivity updateTime updated))

    ;; gog lists resource=spaces/ID and name=the display name; the API name=spaces/ID and displayName
    (define (chat-space raw)
      (let* ((res (ref raw 'resource))
             (nm (ref raw 'name))
             (found (cond ((chat-space-name? res) (cons res (first-text (ref raw 'displayName) nm)))
                          ((chat-space-name? nm) (cons nm (first-text (ref raw 'displayName))))
                          (else #f))))
        (and found
             (let* ((display (cdr found))
                    (kind (string-upcase (or (first-text (ref raw 'spaceType) (ref raw 'type)) "")))
                    (counts (ref raw 'membershipCount)))
               `((name . ,(car found))
                 (display-name . ,display)
                 (type . ,(cond ((member kind '("DIRECT_MESSAGE" "DM")) "DM")
                                ((string=? kind "GROUP_CHAT") "GROUP_CHAT")
                                ((member kind '("ROOM" "SPACE")) "SPACE")
                                (display "SPACE")
                                (else "DM")))
                 (members . ,(or (whole (ref raw 'memberCount))
                                 (+ (or (whole (ref counts 'joinedDirectHumanUserCount)) 0)
                                    (or (whole (ref counts 'joinedGroupCount)) 0))))
                 (last-active . ,(any (lambda (k) (first-text (ref raw k))) active-keys)))))))

    (define (chat-spaces gog . opts)
      (let* ((page (option-ref opts 'page #f))
             (data (gog-read gog (append (list "chat" "spaces" "list" "--max" (number->string (option-ref opts 'max 100)))
                                         (if page (list "--page" page) '())))))
        (values (if (option-ref opts 'raw #f)
                    (filter chat-space (listed data 'spaces))
                    (filter-map chat-space (listed data 'spaces)))
                (next-page data))))

    (define (chat-all-spaces gog . opts)
      (let ((pages (option-ref opts 'pages 20))
            (raw? (option-ref opts 'raw #f))
            (name-of (lambda (s) (ref (chat-space s) 'name))))
        (let loop ((i 0) (page #f) (out '()) (seen '()))
          (let-values (((spaces next) (chat-spaces gog 'max 100 'page page 'raw #t)))
            (let* ((new (filter (lambda (s) (not (member (name-of s) seen))) spaces))
                   (out (append out (if raw? new (map chat-space new))))
                   (seen (append (map name-of new) seen)))
              (cond ((and (not next) (= i 0) (>= (length spaces) 100))
                     (let ((all (filter chat-space (listed (gog-read gog '("chat" "spaces" "list" "--all")) 'spaces))))
                       (if raw? all (map chat-space all))))
                    ((or (not next) (null? spaces) (= (+ i 1) pages)) out)
                    (else (loop (+ i 1) next out seen))))))))

    (define (after-slash s) (let ((i (string-index-of s "/"))) (if i (substring s (+ i 1) (string-length s)) s)))
    (define (last-part s) (let ((parts (string-split s "/"))) (if (null? parts) s (last parts))))

    (define (chat-space-url space . opts)
      (let ((sid (after-slash space)) (thread (option-ref opts 'thread #f)))
        (cond ((equal? (option-ref opts 'type #f) "DM") (string-append "https://chat.google.com/dm/" sid))
              (thread (string-append "https://chat.google.com/room/" sid "/" (last-part thread)))
              (else (string-append "https://chat.google.com/room/" sid)))))

    ;; ---- messages -----------------------------------------------------------

    (define (chat-api gog method params)
      (gog-read gog (list "api" "call" "chat" "v1" method "--params" (data->json params))))

    (define (chat-messages gog space . opts)
      (let* ((page (option-ref opts 'page #f))
             (data (gog-read gog (append (list "chat" "messages" "list" space "--order" "createTime desc"
                                               "--max" (number->string (option-ref opts 'max 100)))
                                         (if page (list "--page" page) '())))))
        (values (listed data 'messages) (next-page data))))

    (define (chat-messages-since gog space since . opts)
      (let* ((thread (option-ref opts 'thread #f))
             (cap (option-ref opts 'max 500))
             (floor (iso->us since))
             (wanted (string-append "createTime > \"" since "\"" (if thread (string-append " AND thread.name = " thread) ""))))
        (let loop ((out '()) (n 0) (page #f))
          (let* ((data (chat-api gog "chat.spaces.messages.list"
                                 (append `((parent . ,space) (pageSize . ,(if (= n 0) 50 100)) (orderBy . "createTime desc")
                                           (filter . ,wanted))
                                         (if (option-ref opts 'deleted #f) '((showDeleted . #t)) '())
                                         (if page `((pageToken . ,page)) '()))))
                 (batch (listed data 'messages)))
            (let walk ((raws batch) (out out) (n n))
              (if (null? raws)
                  (let ((next (next-page data)))
                    (if (or (not next) (null? batch) (>= n cap)) (reverse out) (loop out n next)))
                  (let ((created (and (string? (ref (car raws) 'createTime)) (iso->us (ref (car raws) 'createTime)))))
                    (cond ((not created) (walk (cdr raws) out n))
                          ((and floor (<= created floor)) (reverse out))
                          (else (walk (cdr raws) (cons (car raws) out) (+ n 1)))))))))))

    (define (chat-message-name m) (first-text (ref m 'resource) (ref m 'name)))

    (define (chat-message-thread m)
      (let ((t (ref m 'thread))) (first-text (if (object? t) (ref t 'name) t))))

    (define (chat-attachments m)
      (let ((as (let ((a (array (ref m 'attachment)))) (if (pair? a) a (array (ref m 'attachments))))))
        (filter-map
          (lambda (a)
            (let* ((drive (first-text (ref a 'driveDataRef 'driveFileId)))
                   (media (first-text (ref a 'attachmentDataRef 'resourceName)))
                   (id (first-text (ref a 'name) (ref a 'contentName) media drive)))
              (and id
                   (append `((id . ,id) (filename . ,(or (first-text (ref a 'contentName)) "attachment"))
                             (mime . ,(or (first-text (ref a 'contentType)) "application/octet-stream"))
                             (source . ,(if drive "drive" "upload")))
                           (if (or drive media) `((ref . ,(if drive (string-append "drive:" drive) media))) '())))))
          as)))

    (define (chat-reaction-counts m)
      (filter-map
        (lambda (s)
          (let* ((custom (ref s 'emoji 'customEmoji))
                 (uid (first-text (ref custom 'uid)))
                 (name (or (first-text (ref s 'emoji 'unicode) (ref custom 'emojiName)) (and uid (string-append ":" uid ":"))))
                 (count (whole (ref s 'reactionCount))))
            (and name count (> count 0) `((emoji . ,name) (count . ,count)))))
        (array (ref m 'emojiReactionSummaries))))

    (define (chat-mentioned-users m)
      (filter-map (lambda (ann) (let ((user (ref ann 'userMention 'user))) (and (object? user) user)))
                  (array (ref m 'annotations))))

    (define (chat-meet-code m)
      (any (lambda (ann)
             (let ((link (ref ann 'richLinkMetadata)))
               (and (equal? (ref ann 'type) "RICH_LINK")
                    (equal? (ref link 'richLinkType) "MEET_SPACE")
                    (first-text (ref link 'meetSpaceLinkData 'meetingCode)))))
           (array (ref m 'annotations))))

    ;; ---- people -------------------------------------------------------------

    (define (chat-members gog space . opts)
      (let ((pages (option-ref opts 'pages 10)))
        (let loop ((i 0) (token #f) (found '()))
          (if (= i pages)
              (reverse found)
              (let* ((data (chat-api gog "chat.spaces.members.list"
                                     (append `((parent . ,space) (pageSize . 100)) (if token `((pageToken . ,token)) '()))))
                     (found (append (reverse (filter-map
                                              (lambda (ms)
                                                (let* ((user (ref ms 'member)) (uid (ref user 'name))
                                                       (email (first-text (ref user 'email))))
                                                  (and (equal? (ref user 'type) "HUMAN") (chat-user-name? uid)
                                                       `((id . ,uid) (name . ,(or (first-text (ref user 'displayName)) email uid))
                                                         (email . ,email)))))
                                              (array (ref data 'memberships))))
                                    found))
                     (next (first-text (ref data 'nextPageToken))))
                (if next (loop (+ i 1) next found) (reverse found)))))))

    ;; ---- reactions and writing ------------------------------------------------

    (define (chat-reactions gog message)
      (listed (gog-read gog (list "chat" "messages" "reactions" "list" message "--all")) 'reactions))

    ;; gog's answer to a write, the object under key when it wraps one ({} too: then the object is empty)
    (define (unwrap data key)
      (let ((entry (and (object? data) (assq key data))))
        (if (and entry (or (object? (cdr entry)) (null? (cdr entry)))) (cdr entry) data)))

    (define (chat-react gog message emoji . opts)
      (unwrap (gog-write gog (list "chat" "messages" "react" message emoji) 'allow "chat.messages.react"
                         'timeout (option-ref opts 'timeout (gog-timeout gog)))
              'reaction))

    (define (chat-unreact gog reaction . opts)
      (gog-write gog (list "chat" "messages" "reactions" "delete" reaction) 'allow "chat.messages.reactions.delete"
                 'timeout (option-ref opts 'timeout (gog-timeout gog))))

    (define (chat-send gog space . opts)
      (let ((text (option-ref opts 'text #f))
            (files (let ((fs (option-ref opts 'attach '()))) (if (string? fs) (list fs) fs)))
            (thread (option-ref opts 'thread #f)))
        (when (and (not (text? text)) (null? files)) (error "chat-send: neither text nor files" space))
        (let ((data (gog-write gog (append (list "chat" "messages" "send" space)
                                           (if (text? text) (list (string-append "--text=" text)) '())
                                           (map (lambda (f) (string-append "--attach=" f)) files)
                                           (if thread (list "--thread" thread) '()))
                               'allow "chat.messages.send" 'timeout (option-ref opts 'timeout (gog-timeout gog)))))
          (unwrap data 'message))))

    (define (chat-download gog file-ref path . opts)
      (let* ((cap (option-ref opts 'max-bytes #f))
             (more (append (if cap (list 'max-bytes cap) '()) (list 'timeout (option-ref opts 'timeout (gog-timeout gog))))))
        (if (string-prefix? file-ref "drive:")
            (apply gog-download gog (list "download" (substring file-ref 6 (string-length file-ref)) "--out" path) path
                   more)
            (apply gog-download gog (list "api" "call" "chat" "v1" "chat.media.download" "--params"
                                          (data->json `((resourceName . ,file-ref) (alt . "media"))))
                   path 'stdout #t more))))))
