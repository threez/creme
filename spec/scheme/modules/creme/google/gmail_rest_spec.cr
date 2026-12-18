require "../../../../spec_helper"
require "http/server"
require "base64"
require "json"
require "file_utils"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (scheme write) (creme google api) (creme google gmail) (creme data)) (define out (open-output-string)) (define (emit x) (write x out)) #{src} (get-output-string out)").display_string
end

private POSTS = [] of {String, JSON::Any}

private def message(id : String, thread : String, headers : Hash(String, String), labels = ["INBOX"], text = "hello") : String
  hs = headers.map { |name, value| {"name" => name, "value" => value} }
  {"id" => id, "threadId" => thread, "labelIds" => labels, "historyId" => "500",
   "payload" => {"mimeType" => "text/plain", "headers" => hs, "body" => {"data" => Base64.urlsafe_encode(text, false)}}}.to_json
end

private FAKE = HTTP::Server.new do |context|
  request = context.request
  path = request.path.lchop("/gmail/v1/users/me")
  query = request.query_params
  body = request.body.try(&.gets_to_end) || ""
  reply = ->(status : Int32, text : String) do
    context.response.status_code = status
    context.response.content_type = "application/json"
    context.response.print text
  end
  POSTS << {"#{request.method} #{path}", JSON.parse(body.presence || "{}")} unless request.method == "GET"
  case {request.method, path}
  when {"GET", "/profile"} then reply.call 200, %({"emailAddress":"me@example.com","historyId":"777"})
  when {"GET", "/messages/m1"}
    reply.call 200, message("m1", "t1", {"From" => "Ann <ann@example.org>", "To" => "me@example.com, Bob <bob@example.org>",
                                         "Cc" => "cc@example.org", "Subject" => "Plans", "Message-ID" => "<m1@example.org>",
                                         "References" => "<m0@example.org>", "Reply-To" => "Ann Reply <reply@example.org>"})
  when {"GET", "/messages/m2"}   then reply.call 200, message("m2", "t2", {"From" => "x@example.org", "Subject" => "Re: Hi"}, ["INBOX", "UNREAD"])
  when {"GET", "/messages/gone"} then reply.call 404, %({"error":{"code":404,"message":"Requested entity was not found.","errors":[{"reason":"notFound"}]}})
  when {"GET", "/threads/t1"}    then reply.call 200, %({"id":"t1","messages":[#{message("m1", "t1", {"Subject" => "Plans"})},#{message("m3", "t1", {"Subject" => "Re: Plans"})}]})
  when {"GET", "/threads"}
    if query["pageToken"]? == "p2"
      reply.call 200, %({"threads":[{"id":"t3"}]})
    else
      reply.call 200, %({"threads":[{"id":"t1"},{"id":"t2"}],"nextPageToken":"p2","q":#{query["q"].to_json},"max":#{query["maxResults"].to_json}})
    end
  when {"GET", "/messages"}
    reply.call 200, %({"messages":[{"id":"m1","threadId":"t1"},{"id":"m2","threadId":"t2"}],"nextPageToken":"n2"})
  when {"GET", "/history"}
    if query["startHistoryId"] == "1"
      reply.call 404, %({"error":{"code":404,"message":"Requested entity was not found.","errors":[{"reason":"notFound"}]}})
    elsif query["pageToken"]? == "h2"
      reply.call 200, %({"history":[{"id":"620","labelsRemoved":[{"message":{"id":"m2"},"labelIds":["UNREAD"]}]}],"historyId":"650"})
    else
      reply.call 200, %({"history":[{"id":"610","messagesAdded":[{"message":{"id":"m9","labelIds":["INBOX"]}}]}],"nextPageToken":"h2","historyId":"640"})
    end
  when {"GET", "/labels"}                     then reply.call 200, %({"labels":[{"id":"INBOX","name":"INBOX"},{"id":"Label_7","name":"jaboe/done"}]})
  when {"POST", "/labels"}                    then reply.call 200, %({"id":"Label_9","name":"new"})
  when {"POST", "/messages/batchModify"}      then reply.call 200, ""
  when {"POST", "/threads/t1/modify"}         then reply.call 200, %({"id":"t1"})
  when {"POST", "/messages/send"}             then reply.call 200, %({"id":"sent1","threadId":"t1","labelIds":["SENT"]})
  when {"GET", "/messages/m1/attachments/a1"} then reply.call 200, %({"size":5,"data":"#{Base64.urlsafe_encode("bytes", false)}"})
  else                                             context.response.status_code = 404
  end
end

private PORT = FAKE.bind_unused_port("127.0.0.1").port

spawn { FAKE.listen }
sleep 50.milliseconds

private def api : String
  %((define api (make-google-api "tok" 'base "http://127.0.0.1:#{PORT}" 'retries 0 'sleep (lambda (s) s))))
end

private def sent_mail : String
  Base64.decode_string(POSTS.last[1]["raw"].as_s.tr("-_", "+/"))
end

describe "(creme google gmail) over REST" do
  it "reads a message, a thread and search pages" do
    w("#{api} (emit (ref (gmail-message api \"m1\") 'id)) (emit (map (lambda (m) (ref m 'id)) (gmail-thread api \"t1\")))").should eq(%("m1"("m1" "m3")))
    w("#{api} (let-values (((ids next) (gmail-search-threads api \"in:inbox\" 'max 2))) (emit (list ids next)))").should eq(%((("t1" "t2") "p2")))
    w("#{api} (emit (gmail-thread-ids api \"in:inbox\" 'max 5))").should eq(%(("t1" "t2" "t3")))
    w("#{api} (let-values (((found more) (gmail-search-messages api \"q\" 'max 1))) (emit (list (map (lambda (m) (ref m 'id)) found) more)))").should eq(%((("m1") #t)))
  end

  it "gives a short form of messages when asked for details" do
    w("#{api} (let-values (((found more) (gmail-search-messages api \"q\" 'max 2 'recipients #t))) (emit (map (lambda (m) (list (ref m 'id) (ref m 'subject) (ref m 'cc) (ref m 'labels))) found)))")
      .should eq(%((("m1" "Plans" "cc@example.org" ("INBOX")) ("m2" "Re: Hi" "" ("INBOX" "UNREAD")))))
  end

  it "follows the history over its pages, and says when it is too old" do
    w("#{api} (let-values (((added changes newest) (gmail-history api \"600\"))) (emit (list added changes newest)))")
      .should eq(%((("m9") (((message . "m2") (unread . #f))) "650")))
    w("#{api} (guard (e ((gmail-error? e) (emit (list (gmail-error-kind e) (gmail-history-expired? e))))) (gmail-history api \"1\"))")
      .should eq("(not-found #t)")
    w("#{api} (emit (gmail-history-id api \"m1\"))").should eq(%("500"))
  end

  it "keeps its failures as errors of a kind" do
    w("#{api} (guard (e ((gmail-error? e) (emit (gmail-error-kind e)))) (gmail-message api \"gone\"))").should eq("not-found")
  end

  it "marks, archives, modifies by label name, and makes a label once" do
    POSTS.clear
    w("#{api} (gmail-mark-read api '(\"m1\" \"m2\")) (gmail-archive-thread api \"t1\") (gmail-modify-thread api \"t1\" 'add '(\"jaboe/done\") 'remove '(\"INBOX\" \"UNREAD\"))")
    POSTS[0][1]["ids"].as_a.map(&.as_s).should eq(["m1", "m2"])
    POSTS[0][1]["removeLabelIds"].as_a.map(&.as_s).should eq(["UNREAD"])
    POSTS[1][1]["removeLabelIds"].as_a.map(&.as_s).should eq(["INBOX"])
    POSTS[2][1]["addLabelIds"].as_a.map(&.as_s).should eq(["Label_7"])
    POSTS[2][1]["removeLabelIds"].as_a.map(&.as_s).should eq(["INBOX", "UNREAD"])
    POSTS.clear
    w("#{api} (emit (list (gmail-ensure-label api \"jaboe/done\") (gmail-ensure-label api \"new\")))").should eq("(#f #t)")
    POSTS.map(&.[1]["name"].as_s).should eq(["new"])
  end

  it "downloads an attachment, within a limit" do
    dir = File.tempname("gmail-rest")
    Dir.mkdir_p(dir)
    begin
      w(%(#{api} (gmail-download api "m1" "a1" "#{dir}/f.bin")))
      File.read("#{dir}/f.bin").should eq("bytes")
      w(%(#{api} (guard (e ((gmail-error? e) (emit (gmail-error-kind e)))) (gmail-download api "m1" "a1" "#{dir}/g.bin" 'max-bytes 2)))).should eq("too-large")
    ensure
      FileUtils.rm_rf(dir)
    end
  end

  it "sends a reply to everyone in the thread, with the headers that make it one" do
    POSTS.clear
    w(%(#{api} (emit (call-with-values (lambda () (gmail-sent-ids (gmail-send api 'text "Thanks!" 'reply-to "m1" 'reply-all #t 'from "me@example.com"))) list))))
      .should eq(%(("sent1" "t1")))
    POSTS.last[0].should eq("POST /messages/send")
    POSTS.last[1]["threadId"].as_s.should eq("t1")
    mail = sent_mail
    mail.should contain("To: \"Ann Reply\" <reply@example.org>")
    mail.should contain("bob@example.org")
    mail.should contain("cc@example.org")
    mail.should_not contain("me@example.com,")
    mail.should contain("Subject: Re: Plans")
    mail.should contain("In-Reply-To: <m1@example.org>")
    mail.should contain("References: <m0@example.org> <m1@example.org>")
    mail.should contain("Thanks!")
    mail.should contain("multipart/alternative")
  end

  it "sends a new mail with an attachment, and takes the account's address from the profile" do
    dir = File.tempname("gmail-rest")
    Dir.mkdir_p(dir)
    File.write("#{dir}/a b.txt", "attached text")
    begin
      w(%(#{api} (gmail-send api 'text "see file" 'to '("x@example.org") 'subject "Hi" 'cc '("c@example.org") 'attach '("#{dir}/a b.txt"))))
      mail = sent_mail
      mail.should contain("From: me@example.com")
      mail.should contain("To: x@example.org")
      mail.should contain("Subject: Hi")
      mail.should contain("multipart/mixed")
      mail.should contain("filename=\"a b.txt\"")
      mail.should contain(Base64.strict_encode("attached text"))
      POSTS.last[1].as_h.has_key?("threadId").should be_false
    ensure
      FileUtils.rm_rf(dir)
    end
  end

  it "forwards a message and refuses a send without a recipient" do
    w(%(#{api} (gmail-forward api "m1" 'to '("z@example.org") 'text "FYI" 'from "me@example.com")))
    mail = sent_mail
    mail.should contain("Subject: Fwd: Plans")
    mail.should contain("Forwarded message")
    mail.should contain("hello")
    mail.should_not contain("In-Reply-To")
    w(%(#{api} (guard (e (#t (emit (error-object-message e)))) (gmail-send api 'text "x" 'from "me@example.com")))).should contain("nobody to send to")
  end

  it "adds a signature from a file, as text and as HTML" do
    dir = File.tempname("gmail-rest")
    Dir.mkdir_p(dir)
    File.write("#{dir}/sig.html", "<b>Vincent</b>")
    begin
      w(%(#{api} (gmail-send api 'text "hi" 'to '("x@example.org") 'from "me@example.com" 'signature-file "#{dir}/sig.html")))
      mail = sent_mail
      mail.should contain("-- \nVincent")
      mail.should contain("<b>Vincent</b>")
    ensure
      FileUtils.rm_rf(dir)
    end
  end

  it "does not repeat the delimiter when the signature file already starts with one" do
    dir = File.tempname("gmail-rest")
    Dir.mkdir_p(dir)
    File.write("#{dir}/sig.html", "<div>-- <br><br><b>Vincent</b></div>")
    begin
      w(%(#{api} (gmail-send api 'text "hi" 'to '("x@example.org") 'from "me@example.com" 'signature-file "#{dir}/sig.html")))
      mail = sent_mail
      mail.should contain("-- \nVincent")
      mail.scan(/^--$/m).size.should eq(0) # no bare second delimiter line
      mail.scan(/^-- $/m).size.should eq(1)
      mail.scan("-- <br>").size.should eq(1)
    ensure
      FileUtils.rm_rf(dir)
    end
  end
end
