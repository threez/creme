require "file_utils"
require "json"
require "../../../../spec_helper"

# A stand-in for gog: it logs each call to $DIR/calls and answers Chat API shapes.
private FAKE_GOG = <<-'SH'
  #!/bin/sh
  dir=$(dirname "$0")
  echo "$*" >> "$dir/calls"
  case "$1 $2 $3" in
    "chat spaces list")
      case "$*" in
        *"--page p2"*) echo '{"spaces":[{"resource":"spaces/B","name":"","type":"DM"},{"resource":"spaces/C","name":"Team","lastActiveTime":"2026-12-17T08:00:00Z"}]}' ;;
        *) echo '{"spaces":[{"resource":"spaces/A","name":"Ops","type":"ROOM","memberCount":4},{"resource":"spaces/B","name":"","type":"DM"},{"name":"no space"}],"nextPageToken":"p2"}' ;;
      esac ;;
    "chat messages list") echo '{"messages":[{"resource":"spaces/A/messages/m2","text":"hi"}],"nextPageToken":"n"}' ;;
    "chat messages reactions")
      case "$4" in
        list) echo '{"reactions":[{"name":"spaces/A/messages/m1/reactions/r1","user":{"name":"users/1"},"emoji":{"unicode":"👍"}}]}' ;;
        *) echo '{}' ;;
      esac ;;
    "chat messages react") echo '{"reaction":{"name":"spaces/A/messages/m1/reactions/r2","user":{"name":"users/9"}}}' ;;
    "chat messages send") [ "$4" = spaces/E ] && { echo '{"message":{},"name":"spaces/E/whatever"}'; exit 0; }
      printf '{"message":{"name":"spaces/A/messages/new","nosend":"%s"}}\n' "${GOG_GMAIL_NO_SEND-unset}" ;;
    "api call chat")
      case "$*" in
        *"messages.list"*"pageToken"*) cat "$dir/page2.json" ;;
        *"messages.list"*) cat "$dir/page1.json" ;;
        *"members.list"*) echo '{"memberships":[{"member":{"name":"users/1","type":"HUMAN","displayName":"Anna","email":"anna@x.de"}},{"member":{"name":"users/2","type":"BOT"}},{"member":{"name":"users/3","type":"HUMAN"}}]}' ;;
        *"media.download"*) printf 'bytes' ;;
      esac ;;
    "download F1 --out") printf 'drive-file' > "$4" ;;
  esac
  SH

private CHAT_DIRS = [] of String

private def msg(n : Int32, time : String)
  {name: "spaces/A/messages/m#{n}", createTime: time, text: "t#{n}"}
end

private def chat_env : {String, String}
  dir = File.tempname("chat-spec")
  Dir.mkdir(dir)
  CHAT_DIRS << dir
  path = File.join(dir, "gog")
  File.write(path, FAKE_GOG)
  File.chmod(path, 0o755)
  File.write(File.join(dir, "page1.json"), {messages: [msg(5, "2026-12-17T10:00:00Z"), msg(4, "2026-12-17T09:00:00Z")], nextPageToken: "q2"}.to_json)
  File.write(File.join(dir, "page2.json"), {messages: [msg(3, "2026-12-17T08:30:00Z"), msg(2, "2026-12-17T07:00:00Z")]}.to_json)
  {dir, path}
end

private def cw(path : String, src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, <<-SCM).write_string
    (import (scheme base) (creme data) (creme file) (creme google gog) (creme google chat))
    (define g (make-gog 'path #{Creme::SchemeStr.new(path).write_string} 'timeout 5))
    #{src}
    SCM
end

private def calls(dir : String) : Array(String)
  File.read_lines(File.join(dir, "calls"))
end

private RICH = JSON.parse(<<-JSON).to_json
  {"name":"spaces/A/messages/m1","thread":{"name":"spaces/A/threads/t1"},
   "attachment":[{"name":"spaces/A/messages/m1/attachments/a1","contentName":"a.pdf","contentType":"application/pdf",
                  "attachmentDataRef":{"resourceName":"res-1"}},
                 {"contentName":"doc","driveDataRef":{"driveFileId":"F1"}}, {"contentType":"x/none"}],
   "emojiReactionSummaries":[{"emoji":{"unicode":"👍"},"reactionCount":2},{"emoji":{"customEmoji":{"uid":"u7"}},"reactionCount":1},
                             {"emoji":{"unicode":"x"},"reactionCount":0}],
   "annotations":[{"type":"USER_MENTION","userMention":{"user":{"name":"users/1","displayName":"Anna"}}},
                  {"type":"RICH_LINK","richLinkMetadata":{"richLinkType":"MEET_SPACE","meetSpaceLinkData":{"meetingCode":"abc-defg-hij"}}}]}
  JSON

describe "(creme google chat)" do
  after_all { CHAT_DIRS.each { |dir| FileUtils.rm_rf(dir) } }

  it "lists spaces page by page in one shape" do
    dir, path = chat_env
    cw(path, <<-SCM).should eq(%(((((name . "spaces/A") (display-name . "Ops") (type . "SPACE") (members . 4) (last-active . #f)) ((name . "spaces/B") (display-name . #f) (type . "DM") (members . 0) (last-active . #f)) ((name . "spaces/C") (display-name . "Team") (type . "SPACE") (members . 0) (last-active . "2026-12-17T08:00:00Z"))) "p2")))
      (list (chat-all-spaces g) (call-with-values (lambda () (chat-spaces g)) (lambda (s next) next)))
      SCM
    cw(path, %((map (lambda (s) (ref s 'resource)) (chat-all-spaces g 'raw #t)))).should eq(%(("spaces/A" "spaces/B" "spaces/C")))
    calls(dir).first(2).should eq([
      "chat spaces list --max 100 --json --readonly --gmail-no-send --no-input --color=never",
      "chat spaces list --max 100 --page p2 --json --readonly --gmail-no-send --no-input --color=never",
    ])
  end

  it "reads messages since a time, page by page, newest first" do
    dir, path = chat_env
    cw(path, <<-SCM).should eq(%((("spaces/A/messages/m5" "spaces/A/messages/m4" "spaces/A/messages/m3") ("spaces/A/messages/m5" "spaces/A/messages/m4") ("spaces/A/messages/m2") "n")))
      (list (map chat-message-name (chat-messages-since g "spaces/A" "2026-12-17T08:00:00Z"))
            (map chat-message-name (chat-messages-since g "spaces/A" "2026-12-17T08:00:00Z" 'max 1))
            (call-with-values (lambda () (chat-messages g "spaces/A")) (lambda (ms next) (map chat-message-name ms)))
            (call-with-values (lambda () (chat-messages g "spaces/A")) (lambda (ms next) next)))
      SCM
    calls(dir).first.should eq(%(api call chat v1 chat.spaces.messages.list --params {"parent":"spaces/A","pageSize":50,"orderBy":"createTime desc","filter":"createTime > \\"2026-12-17T08:00:00Z\\""} --json --readonly --gmail-no-send --no-input --color=never))
  end

  it "reads a message's thread, files, reactions, mentions and Meet call" do
    _, path = chat_env
    cw(path, <<-SCM).should eq(%(("spaces/A/threads/t1" (((id . "spaces/A/messages/m1/attachments/a1") (filename . "a.pdf") (mime . "application/pdf") (source . "upload") (ref . "res-1")) ((id . "doc") (filename . "doc") (mime . "application/octet-stream") (source . "drive") (ref . "drive:F1"))) (((emoji . "👍") (count . 2)) ((emoji . ":u7:") (count . 1))) ("users/1") "abc-defg-hij")))
      (define m (json->data #{Creme::SchemeStr.new(RICH).write_string}))
      (list (chat-message-thread m) (chat-attachments m) (chat-reaction-counts m)
            (map (lambda (u) (ref u 'name)) (chat-mentioned-users m)) (chat-meet-code m))
      SCM
  end

  it "lists human members, reacts, sends and downloads" do
    dir, path = chat_env
    cw(path, <<-SCM).should eq(%(((((id . "users/1") (name . "Anna") (email . "anna@x.de")) ((id . "users/3") (name . "users/3") (email . #f))) ("spaces/A/messages/m1/reactions/r1") "users/9" "spaces/A/messages/new" "bytes" "drive-file")))
      (define out (string-append #{Creme::SchemeStr.new(dir).write_string} "/out"))
      (list (chat-members g "spaces/A")
            (map (lambda (r) (ref r 'name)) (chat-reactions g "spaces/A/messages/m1"))
            (ref (chat-react g "spaces/A/messages/m1" "👍") 'user 'name)
            (ref (chat-send g "spaces/A" 'text "hi <users/1>" 'thread "spaces/A/threads/t1" 'attach "/tmp/a.pdf") 'name)
            (begin (chat-download g "res-1" out) (file-read out))
            (begin (chat-download g "drive:F1" out) (file-read out)))
      SCM
    cw(path, %((chat-send g "spaces/E" 'text "x"))).should eq("()")
    writes = calls(dir).select(&.includes?("--enable-commands-exact")).reject(&.includes?("spaces/E"))
    writes.should eq([
      "chat messages react spaces/A/messages/m1 👍 --json --no-input --color=never --enable-commands-exact=chat.messages.react --gmail-no-send",
      "chat messages send spaces/A --text=hi <users/1> --attach=/tmp/a.pdf --thread spaces/A/threads/t1 --json --no-input --color=never --enable-commands-exact=chat.messages.send --gmail-no-send",
    ])
  end

  it "knows Chat's names and links" do
    _, path = chat_env
    cw(path, <<-SCM).should eq(%((#t #f #t #t #t "spaces/A" "<users/a@x.de>" "<users/1>" "https://chat.google.com/dm/B" "https://chat.google.com/room/A/t1" "https://chat.google.com/room/A")))
      (list (chat-space-name? "spaces/A") (chat-space-name? "spaces/A/threads/t")
            (chat-thread-name? "spaces/A/threads/t") (chat-message-name? "spaces/A/messages/m.1") (chat-user-name? "users/1")
            (chat-thread-space "spaces/A/threads/t") (chat-mention "a@x.de") (chat-mention "users/1")
            (chat-space-url "spaces/B" 'type "DM") (chat-space-url "spaces/A" 'thread "spaces/A/threads/t1")
            (chat-space-url "spaces/A"))
      SCM
    cw(path, <<-'SCM').should eq("(#f #f #f #f #f)")
      (list (chat-space-name? "spaces/A\n") (chat-thread-name? "spaces/A/threads/t\n") (chat-thread-space "spaces/A/threads/t\n")
            (chat-message-name? "spaces/A/messages/m\n") (chat-user-name? "users/1\n"))
      SCM
  end
end
