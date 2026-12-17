require "../../../spec_helper"
require "http/server"
require "uri"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme oauth2) (creme string) (creme data)) #{src}").write_string
end

# What the fake provider saw last, by path.
private SEEN = {} of String => Hash(String, String)

private FAKE = HTTP::Server.new do |context|
  request = context.request
  form = URI::Params.parse(request.body.try(&.gets_to_end) || "").to_h
  SEEN[request.path] = form
  json = ->(status : Int32, body : String) do
    context.response.status_code = status
    context.response.content_type = "application/json"
    context.response.print body
  end
  case request.path
  when "/token"
    if form["client_secret"] != "s3cret"
      json.call 401, %({"error":"invalid_client","error_description":"Unauthorized"})
    elsif form["grant_type"] == "authorization_code"
      if form["code"] == "good" && form["code_verifier"] == "ver"
        json.call 200, %({"access_token":"AT1","refresh_token":"RT1","expires_in":3599,"scope":"a b","token_type":"Bearer"})
      else
        json.call 400, %({"error":"invalid_grant","error_description":"Bad Request"})
      end
    elsif form["refresh_token"] == "RT1"
      json.call 200, %({"access_token":"AT2","expires_in":1800,"scope":"#{form["scope"]? || "a b"}","token_type":"Bearer"})
    elsif form["refresh_token"] == "flaky"
      json.call 503, %({"error":{"code":503}})
    elsif form["refresh_token"] == "html"
      json.call 502, "<html>bad gateway</html>"
    elsif form["refresh_token"] == "scope"
      json.call 400, %({"error":"invalid_scope"})
    else
      json.call 400, %({"error":"invalid_grant","error_description":"Token has been expired or revoked."})
    end
  when "/revoke"
    form["token"] == "RT1" ? json.call(200, "{}") : json.call(400, %({"error":"invalid_token","error_description":"Token not found"}))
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

describe "(creme oauth2)" do
  it "makes a PKCE pair whose challenge is the S256 of the verifier" do
    w(%((let-values (((v c) (oauth2-pkce))) (list (string-length v) (string-length c) (string-contains? c "=") (string-contains? c "+")))))
      .should eq("(64 43 #f #f)")
    # two pairs differ
    w(%((let-values (((v1 c1) (oauth2-pkce)) ((v2 c2) (oauth2-pkce))) (list (string=? v1 v2) (string=? c1 c2))))).should eq("(#f #f)")
  end

  it "builds the authorization URL" do
    w(%((oauth2-authorization-url "https://a.example/auth" "cid" "http://127.0.0.1:1/cb" '("s1" "s 2") 'state "st" 'challenge "ch" 'login-hint "me@example.com" 'extra '(("access_type" . "offline")))))
      .should eq(%("https://a.example/auth?response_type=code&client_id=cid&redirect_uri=http%3A%2F%2F127.0.0.1%3A1%2Fcb&scope=s1%20s%202&state=st&code_challenge=ch&code_challenge_method=S256&login_hint=me%40example.com&access_type=offline"))
    w(%((oauth2-authorization-url "https://a.example/auth?x=1" "cid" "r" '("s")))).should eq(%("https://a.example/auth?x=1&response_type=code&client_id=cid&redirect_uri=r&scope=s"))
  end

  it "exchanges a code for a token and sends the verifier" do
    w(%((let ((t (oauth2-exchange-code "#{base}/token" "cid" "s3cret" "good" "http://r/cb" 'verifier "ver" 'now 1000))) (list (oauth2-token-access t) (oauth2-token-refresh t) (oauth2-token-expires-at t) (oauth2-token-scopes t)))))
      .should eq(%(("AT1" "RT1" 4599 ("a" "b"))))
    SEEN["/token"]["code_verifier"].should eq("ver")
    SEEN["/token"]["redirect_uri"].should eq("http://r/cb")
    SEEN["/token"]["client_id"].should eq("cid")
  end

  it "refreshes, asking for a subset of the scopes" do
    w(%((let ((t (oauth2-refresh "#{base}/token" "cid" "s3cret" "RT1" 'scopes '("a") 'now 2000))) (list (oauth2-token-access t) (oauth2-token-refresh t) (oauth2-token-expires-at t) (oauth2-token-scopes t)))))
      .should eq(%(("AT2" #f 3800 ("a"))))
    SEEN["/token"]["scope"].should eq("a")
  end

  it "tells whether a token is about to expire" do
    token = %('((access_token . "x") (expires_at . 1000) (scope . "") (token_type . "Bearer")))
    w(%((let ((t #{token})) (list (oauth2-token-expired? t 'now 900) (oauth2-token-expired? t 'now 950) (oauth2-token-expired? t 'now 950 'margin 10)))))
      .should eq("(#f #t #f)")
  end

  it "names the failures" do
    probe = ->(call : String) { w(%((guard (e ((oauth2-error? e) (list (oauth2-error-kind e) (oauth2-error-status e) (oauth2-error-description e) (error-object-message e)))) #{call}))) }
    probe.call(%((oauth2-exchange-code "#{base}/token" "cid" "s3cret" "bad" "r"))).should eq(%((invalid-grant 400 "Bad Request" "oauth2: invalid-grant: Bad Request")))
    probe.call(%((oauth2-refresh "#{base}/token" "cid" "wrong" "RT1"))).should eq(%((invalid-client 401 "Unauthorized" "oauth2: invalid-client: Unauthorized")))
    probe.call(%((oauth2-refresh "#{base}/token" "cid" "s3cret" "gone"))).should eq(%((invalid-grant 400 "Token has been expired or revoked." "oauth2: invalid-grant: Token has been expired or revoked.")))
    probe.call(%((oauth2-refresh "#{base}/token" "cid" "s3cret" "scope"))).should eq(%((invalid-scope 400 "invalid_scope" "oauth2: invalid-scope: invalid_scope")))
    probe.call(%((oauth2-refresh "#{base}/token" "cid" "s3cret" "flaky"))).should eq(%((server 503 "" "oauth2: server")))
    probe.call(%((oauth2-refresh "#{base}/token" "cid" "s3cret" "html"))).should eq(%((server 502 "" "oauth2: server")))
    probe.call(%((oauth2-refresh "http://127.0.0.1:1/token" "cid" "s3cret" "RT1")))[0, 14].should eq("(unreachable #")
  end

  it "revokes a token" do
    w(%((oauth2-revoke "#{base}/revoke" "RT1"))).should eq("#t")
    w(%((guard (e ((oauth2-error? e) (list (oauth2-error-kind e) (oauth2-error-description e)))) (oauth2-revoke "#{base}/revoke" "nope"))))
      .should eq(%((failed "Token not found")))
  end
end
