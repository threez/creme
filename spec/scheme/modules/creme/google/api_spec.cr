require "../../../../spec_helper"
require "http/server"
require "json"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme google api) (creme data)) #{src}").write_string
end

private HITS      = Hash(String, Int32).new(0)
private AUTHS     = [] of String
private LAST_BODY = [""]

private FAKE = HTTP::Server.new do |context|
  request = context.request
  path = request.path
  HITS["#{request.method} #{path}"] += 1
  count = HITS["#{request.method} #{path}"]
  AUTHS << (request.headers["Authorization"]? || "")
  reply = ->(status : Int32, body : String) do
    context.response.status_code = status
    context.response.content_type = "application/json"
    context.response.print body
  end
  err = ->(status : Int32, reason : String, message : String) do
    reply.call status, %({"error":{"code":#{status},"message":#{message.to_json},"status":"X","errors":[{"reason":#{reason.to_json}}]}})
  end
  case path
  when "/ok" then reply.call 200, %({"query":#{request.query_params.to_h.to_json}})
  when "/echo"
    LAST_BODY[0] = request.body.try(&.gets_to_end) || ""
    reply.call 200, %({"type":#{(request.headers["Content-Type"]? || "").to_json},"body":#{LAST_BODY[0].to_json}})
  when "/pages"
    token = request.query_params["pageToken"]? || ""
    case token
    when ""   then reply.call 200, %({"items":[1,2],"nextPageToken":"p2"})
    when "p2" then reply.call 200, %({"items":[3,4],"nextPageToken":"p3"})
    else           reply.call 200, %({"items":[5]})
    end
  when "/rate"      then count == 1 ? (context.response.headers["Retry-After"] = "0"; err.call(429, "rateLimitExceeded", "slow down")) : reply.call(200, %({"ok":true}))
  when "/flaky"     then count <= 2 ? err.call(503, "backendError", "try later") : reply.call(200, %({"ok":true}))
  when "/down"      then err.call 503, "backendError", "try later"
  when "/fresh"     then request.headers["Authorization"]? == "Bearer fresh" ? reply.call(200, %({"ok":true})) : err.call(401, "authError", "Invalid Credentials")
  when "/setup"     then err.call 403, "accessNotConfigured", "API not enabled"
  when "/quota"     then err.call 403, "userRateLimitExceeded", "too many"
  when "/forbidden" then err.call 403, "forbidden", "no"
  when "/missing"   then err.call 404, "notFound", "gone"
  when "/bad"       then err.call 400, "invalidArgument", "bad request"
  when "/html"      then reply.call 200, "<html>no</html>"
  when "/empty"     then reply.call 200, ""
  when "/raw"
    context.response.content_type = "application/octet-stream"
    context.response.write Bytes[0, 255, 10]
  else
    context.response.status_code = 404
  end
end

private PORT = FAKE.bind_unused_port("127.0.0.1").port

spawn { FAKE.listen }
sleep 50.milliseconds

private def base : String
  "http://127.0.0.1:#{PORT}"
end

# an api whose waits are skipped, with the given token source
private def api(token = %("tok")) : String
  %((make-google-api #{token} 'sleep (lambda (s) s)))
end

private def failure(call : String) : String
  w(%((guard (e ((google-error? e) (list (google-error-kind e) (google-error-status e) (google-error-reason e)))) #{call})))
end

describe "(creme google api)" do
  it "sends the bearer token and the query, and gives the JSON as data" do
    w(%((ref (google-get #{api} "#{base}/ok" 'query '(("a" . 1) ("b" . ("x" "y")) ("c" . #f))) 'query 'a))).should eq(%("1"))
    AUTHS.last.should eq("Bearer tok")
  end

  it "sends JSON and text bodies" do
    w(%((let ((r (google-post #{api} "#{base}/echo" 'json '((n . 1))))) (list (ref r 'type) (ref r 'body))))).should eq(%(("application/json" "{\\"n\\":1}")))
    w(%((let ((r (google-put #{api} "#{base}/echo" 'body "hi" 'content-type "text/x"))) (list (ref r 'type) (ref r 'body))))).should eq(%(("text/x" "hi")))
  end

  it "follows pages and stops at max" do
    w(%((google-pages #{api} "#{base}/pages" 'items))).should eq("(1 2 3 4 5)")
    w(%((google-pages #{api} "#{base}/pages" 'items 'max 3 'size 2))).should eq("(1 2 3)")
  end

  it "reads an empty answer, raw bytes, and refuses a non-JSON answer" do
    w(%((google-get #{api} "#{base}/empty"))).should eq("()")
    w(%((google-get #{api} "#{base}/raw" 'raw #t))).should eq("#u8(0 255 10)")
    failure(%((google-get #{api} "#{base}/html"))).should eq("(parse 200 #f)")
  end

  it "retries a 429 and a read's 5xx, but not a write's 5xx" do
    w(%((ref (google-get #{api} "#{base}/rate") 'ok))).should eq("#t")
    HITS["GET /rate"].should eq(2)
    w(%((ref (google-get #{api} "#{base}/flaky") 'ok))).should eq("#t")
    HITS["GET /flaky"].should eq(3)
    failure(%((google-post #{api} "#{base}/flaky" 'json '((a . 1))))).should eq("(unknown-outcome 503 \"backendError\")")
    HITS["POST /flaky"].should eq(1)
    failure(%((google-get (make-google-api "t" 'retries 0 'sleep (lambda (s) s)) "#{base}/down"))).should eq("(transient 503 \"backendError\")")
    HITS["GET /down"].should eq(1)
  end

  it "asks a token source for a fresh token after a 401, once" do
    source = %((lambda (scopes force?) (if force? "fresh" "stale")))
    w(%((ref (google-get #{api(source)} "#{base}/fresh" 'scopes '("s1")) 'ok))).should eq("#t")
    HITS["GET /fresh"].should eq(2)
    failure(%((google-get #{api} "#{base}/fresh"))).should eq("(auth 401 \"authError\")")
    HITS["GET /fresh"].should eq(3)
  end

  it "passes the scopes to the token source" do
    w(%((let ((seen '())) (google-get (make-google-api (lambda (scopes force?) (set! seen scopes) "t")) "#{base}/ok" 'scopes '("a" "b")) seen))).should eq(%(("a" "b")))
  end

  it "names the failures" do
    failure(%((google-get #{api} "#{base}/setup"))).should eq(%((setup 403 "accessNotConfigured")))
    failure(%((google-get #{api} "#{base}/quota"))).should eq(%((rate-limited 403 "userRateLimitExceeded")))
    failure(%((google-get #{api} "#{base}/forbidden"))).should eq(%((forbidden 403 "forbidden")))
    failure(%((google-get #{api} "#{base}/missing"))).should eq(%((not-found 404 "notFound")))
    failure(%((google-post #{api} "#{base}/bad" 'json '((a . 1))))).should eq(%((invalid 400 "invalidArgument")))
    w(%((guard (e ((google-error? e) (error-object-message e))) (google-get #{api} "#{base}/missing")))).should eq(%("google api: 404 gone"))
  end

  it "tells an unreachable host from a failed answer" do
    failure(%((google-get #{api} "http://127.0.0.1:1/x"))).should eq(%((transient #f "unreachable")))
    failure(%((google-post #{api} "http://127.0.0.1:1/x" 'json '((a . 1))))).should eq(%((transient #f "unreachable")))
  end
end
