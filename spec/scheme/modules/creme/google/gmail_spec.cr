require "base64"
require "file_utils"
require "json"
require "../../../../spec_helper"

# A stand-in for gog: it logs each call's arguments to $DIR/calls and answers from the files next to it, so the spec
# sees what (creme google gmail) asked for and gives it Gmail API answers.
private FAKE_GOG = <<-'SH'
  #!/bin/sh
  dir=$(dirname "$0")
  echo "$*" >> "$dir/calls"
  case "$1 $2" in
    "gmail raw")
      case "$3" in
        m1) cat "$dir/m1.json" ;;
        m9) echo '{"id":"m9","historyId":"4711"}' ;;
        *) echo "Error 404: Requested entity was not found." >&2; exit 1 ;;
      esac ;;
    "gmail archive") [ "$4" = slow ] && sleep 3; echo '{}' ;;
    "gmail thread") echo '{"thread":{"id":"t1","messages":[{"id":"a"},{"snippet":"no id"},{"id":"b"}]}}' ;;
    "gmail search")
      case "$*" in
        *"--page p2"*) echo '{"threads":[{"id":"t3"},{"id":"t2"}]}' ;;
        *) echo '{"threads":[{"id":"t1"},{"id":"t2"}],"nextPageToken":"p2"}' ;;
      esac ;;
    "gmail messages") echo '{"messages":[{"id":"m9","threadId":"t9"}],"nextPageToken":"x"}' ;;
    "gmail history")
      case "$4" in
        old) echo "Error 404: Requested entity was not found." >&2; exit 1 ;;
        *) cat "$dir/history.json" ;;
      esac ;;
    "gmail labels")
      case "$3" in
        list) echo '{"labels":[{"id":"L1","name":"Done"}]}' ;;
        *) echo '{"id":"L2"}' ;;
      esac ;;
    "gmail send")
      shift 2
      while [ $# -gt 0 ]; do
        case "$1" in
          --body-file) cp "$2" "$dir/sent.txt" ;;
          --body-html-file) cp "$2" "$dir/sent.html" ;;
          --raw-file) cp "$2" "$dir/sent.eml" ;;
        esac
        shift
      done
      printf '{"id":"s1","threadId":"t1","nosend":"%s"}\n' "${GOG_GMAIL_NO_SEND-unset}" ;;
    *) echo '{}' ;;
  esac
  SH

private GMAIL_DIRS = [] of String

private def b64url(text : String | Bytes) : String
  Base64.urlsafe_encode(text, padding: false)
end

private def header(name, value)
  {"name" => name, "value" => value}
end

# A message as `gog gmail raw --format full` gives one: a plain and an HTML part (the plain one in ISO-8859-1), a PDF
# by attachment id, an inline image, and a reaction part.
private def message_json : String
  {
    id: "m1", threadId: "t1", labelIds: ["INBOX", "UNREAD"], historyId: "100",
    payload: {
      mimeType: "multipart/mixed", headers: [header("From", "Anna <anna@x.de>"), header("Subject", "Grüße"),
                                             header("subject", "second"), header("Message-ID", "<a1@x.de>")],
      parts: [
        {partId: "0", mimeType: "multipart/alternative", parts: [
          {partId: "0.0", mimeType: "text/plain", headers: [header("Content-Type", "text/plain; charset=\"iso-8859-1\"")],
           body: {data: b64url(Bytes[0x47, 0x72, 0xFC, 0xDF, 0x65]), size: 5}},
          {partId: "0.1", mimeType: "text/html", body: {data: b64url("<p>Grüße</p>"), size: 14}},
        ]},
        {partId: "1", mimeType: "application/pdf", filename: "a.pdf", body: {attachmentId: "ATT1", size: "2048"}},
        {partId: "2", mimeType: "image/png", filename: "logo.png",
         headers: [header("Content-ID", "<logo@x>"), header("Content-Disposition", "inline")],
         body: {data: b64url("png"), size: 3}},
        {partId: "3", mimeType: "text/vnd.google.email-reaction+json", body: {data: b64url(%({"emoji":" 👍 ","version":1}))}},
      ],
    },
  }.to_json
end

private def history_json : String
  {
    historyId: "205",
    history:   [
      {id: "201", messagesAdded: [{message: {id: "n1", labelIds: ["INBOX"]}}, {message: {id: "d1", labelIds: ["DRAFT"]}},
                                  {message: {id: "o1", labelIds: ["CATEGORY_UPDATES"]}}, {message: {id: "n2"}}]},
      {id: "210", labelsRemoved: [{message: {id: "r1"}, labelIds: ["UNREAD"]}], labelsAdded: [{message: {id: "u1"}, labelIds: ["STARRED"]}]},
      {id: "202", messagesDeleted: [{message: {id: "x1"}}], messagesAdded: [{message: {id: "n1", labelIds: ["INBOX"]}}]},
    ],
  }.to_json
end

private def gmail_env : {String, String}
  dir = File.tempname("gmail-spec")
  Dir.mkdir(dir)
  GMAIL_DIRS << dir
  path = File.join(dir, "gog")
  File.write(path, FAKE_GOG)
  File.chmod(path, 0o755)
  File.write(File.join(dir, "m1.json"), message_json)
  File.write(File.join(dir, "history.json"), history_json)
  {dir, path}
end

private def mw(path : String, src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, <<-SCM).write_string
    (import (scheme base) (creme data) (creme google gog) (creme google gmail) (creme regex))
    (define g (make-gog 'path #{Creme::SchemeStr.new(path).write_string} 'timeout 5))
    (define (kind thunk) (guard (e ((gog-error? e) (gog-error-kind e))) (thunk)))
    #{src}
    SCM
end

private def calls(dir : String) : Array(String)
  File.read_lines(File.join(dir, "calls")).map(&.sub(/ --account .*$/, ""))
end

describe "(creme google gmail)" do
  after_all { GMAIL_DIRS.each { |dir| FileUtils.rm_rf(dir) } }

  it "reads a message's headers, bodies, files and reaction" do
    dir, path = gmail_env
    mw(path, <<-SCM).should eq(%((("from" . "Anna <anna@x.de>") "Grüße" "<a1@x.de>" ("0" "0.0" "0.1" "1" "2" "3") "Grüße" "<p>Grüße</p>" (((id . "1") (filename . "a.pdf") (mime . "application/pdf") (size . 2048) (inline . #f) (part . "1") (attachment . "ATT1")) ((id . "2") (filename . "logo.png") (mime . "image/png") (size . 3) (inline . #t) (part . "2") (content-id . "logo@x"))) "👍")))
      (define m (gmail-message g "m1"))
      (let-values (((text html files) (gmail-body m)))
        (list (car (gmail-headers m)) (gmail-header m "SUBJECT") (gmail-header m "message-id")
              (map (lambda (p) (or (ref p 'partId) "top")) (cdr (gmail-parts m))) text html files (gmail-reaction m)))
      SCM
    calls(dir).should eq(["gmail raw m1 --format full --readonly --gmail-no-send --no-input --color=never"])
  end

  it "finds a part by id, else by filename and size" do
    _, path = gmail_env
    mw(path, <<-SCM).should eq(%(("1" "2" #f "png")))
      (define m (gmail-message g "m1"))
      (list (ref (gmail-find-part m 'part "1" 'filename "logo.png") 'partId)
            (ref (gmail-find-part m 'part "9" 'filename "logo.png" 'size 3) 'partId)
            (gmail-find-part m 'filename "logo.png" 'size 4)
            (utf8->string (gmail-part-bytes (gmail-find-part m 'filename "logo.png"))))
      SCM
  end

  it "reads threads, searches page by page and history" do
    dir, path = gmail_env
    mw(path, <<-SCM).should eq(%((("a" "b") ("t1" "t2" "t3") ("t1") (((("id" . "m9") ("threadId" . "t9"))) #t) ("n1" "n2") (((message . "r1") (unread . #f)) ((message . "x1") (deleted . #t))) "210" not-found #t "4711")))
      (define (pairs x) (map (lambda (e) (cons (symbol->string (car e)) (cdr e))) x))
      (list (map (lambda (m) (ref m 'id)) (gmail-thread g "t1"))
            (gmail-thread-ids g "in:inbox" 'max 5)
            (gmail-thread-ids g "in:inbox" 'max 1)
            (let-values (((found more?) (gmail-search-messages g "in:sent" 'max 1))) (list (map pairs found) more?))
            (let-values (((added changes newest) (gmail-history g "200"))) added)
            (let-values (((added changes newest) (gmail-history g "200"))) changes)
            (let-values (((added changes newest) (gmail-history g "200"))) newest)
            (kind (lambda () (gmail-history g "old")))
            (guard (e (#t (gmail-history-expired? e))) (gmail-history g "old"))
            (gmail-history-id g))
      SCM
    calls(dir).should contain("gmail search in:inbox --max 3 --page p2 --json --readonly --gmail-no-send --no-input --color=never")
    calls(dir).should contain("gmail history --since 200 --max 500 --all --json --readonly --gmail-no-send --no-input --color=never")
    calls(dir).should contain("gmail raw m9 --format minimal --readonly --gmail-no-send --no-input --color=never")
  end

  it "sends text with its HTML, enabling only the send" do
    dir, path = gmail_env
    mw(path, <<-'SCM').should eq(%(("s1" "t1" "unset")))
      (define answer (gmail-send g 'text "Hi <you>\n\nsee https://x.org." 'to '("b@x.de" "c@x.de") 'reply-to "m1"
                                 'subject "Re: x" 'cc "d@x.de"))
      (let-values (((id thread) (gmail-sent-ids answer))) (list id thread (ref answer 'nosend)))
      SCM
    File.read(File.join(dir, "sent.txt")).should eq("Hi <you>\n\nsee https://x.org.")
    File.read(File.join(dir, "sent.html")).should eq(%(<div><p>Hi &lt;you&gt;</p>\n<p>see <a href="https://x.org">https://x.org</a>.</p></div>))
    call = calls(dir).last
    call.should match(/^gmail send --body-file \S+body.txt --body-html-file \S+body.html --reply-to-message-id m1 --to b@x.de,c@x.de --subject Re: x --cc d@x.de --json --no-input --color=never --enable-commands-exact=gmail.send$/)
  end

  it "writes a reaction mail Gmail shows as one" do
    dir, path = gmail_env
    mw(path, <<-SCM).should eq(%("s1"))
      (ref (gmail-send-raw g (gmail-reaction-mail 'from "Me <me@x.de>" 'to '("Anna <anna@x.de>") 'in-reply-to "<a1@x.de>"
                                                  'references "<a0@x.de>" 'subject "Grüße" 'emoji "👍")
                           'thread "t1")
           'id)
      SCM
    mail = File.read(File.join(dir, "sent.eml"))
    mail.should contain(%(From: "Me" <me@x.de>\n))
    mail.should contain(%(To: "Anna" <anna@x.de>\n))
    mail.should contain("Subject: Re: =?utf-8?q?Gr=C3=BC=C3=9Fe?=\n")
    mail.should contain("In-Reply-To: <a1@x.de>\nReferences: <a0@x.de> <a1@x.de>\n")
    mail.should match(/Message-ID: <[0-9.]+@x\.de>\n/)
    mail.should contain(%(Content-Type: multipart/alternative;))
    mail.should contain("Content-Type: text/vnd.google.email-reaction+json; charset=\"utf-8\"")
    mail.should contain(%({"emoji":"👍","version":1}))
    calls(dir).last.should match(/^gmail send --raw-file \S+mail.eml --thread-id t1 /)
    mw(path, <<-SCM).should eq(%(("Re: a b" "gmail-reaction-mail: a line break in Subject" "gmail-reaction-mail: a line break in To")))
      (define (try . opts)
        (guard (e ((error-object? e) (error-object-message e)))
          (let ((m (apply gmail-reaction-mail 'from "me@x.de" 'in-reply-to "<a1@x.de>" 'emoji "x" opts)))
            (cadr (regexp-search (regexp "Subject: ([^\n]*)") m)))))
      (list (try 'subject "a\n b") (try 'subject "a\nBcc: x@y.de") (try 'to '("a@x.de\r\nBcc: x@y.de")))
      SCM
  end

  it "marks, labels and modifies with one command enabled each" do
    dir, path = gmail_env
    mw(path, <<-SCM).should eq("(#f #t)")
      (gmail-mark-read g '("m1" "m2"))
      (gmail-mark-read g '())
      (gmail-archive-thread g "t1")
      (gmail-modify-thread g "t1" 'remove '("INBOX" "UNREAD") 'add "Done")
      (list (gmail-ensure-label g "Done") (gmail-ensure-label g "Later"))
      SCM
    mw(path, %((guard (e ((gog-error? e) (list (gog-error-kind e) (error-object-message e)))) (gmail-archive-thread g "slow" 'timeout 1))))
      .should eq(%((unknown-outcome "gog gmail archive --thread timed out after 1s")))
    writes = calls(dir).reject(&.includes?("--readonly")).reject(&.includes?("slow"))
    writes.should eq([
      "gmail mark-read m1 m2 --json --no-input --color=never --enable-commands-exact=gmail.mark-read --gmail-no-send",
      "gmail archive --thread t1 --json --no-input --color=never --enable-commands-exact=gmail.archive --gmail-no-send",
      "gmail thread modify t1 --remove INBOX,UNREAD --add Done --json --no-input --color=never --enable-commands-exact=gmail.thread.modify --gmail-no-send",
      "gmail labels create Later --json --no-input --color=never --enable-commands-exact=gmail.labels.create --gmail-no-send",
    ])
  end

  it "reads history answers in each of gog's shapes, and links" do
    _, path = gmail_env
    mw(path, <<-SCM).should eq(%(((("m1" "m2") () "9") (("n1") () "7") "https://mail.google.com/mail/u/1/#all/t1" "https://mail.google.com/mail/?authuser=a@x.de#all/t1")))
      (list (call-with-values (lambda () (gmail-history-changes '((historyId . 9) (messages "m1" ((id . "m2")))))) list)
            (call-with-values (lambda () (gmail-history-changes '(((id . "7") (messagesAdded ((message (id . "n1")))))))) list)
            (gmail-web-url "t1" 'user 1)
            (gmail-web-url "t1" 'account "a@x.de"))
      SCM
  end
end
