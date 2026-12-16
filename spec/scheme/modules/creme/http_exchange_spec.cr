require "../../../spec_helper"
require "socket"

private def run(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, <<-SCHEME).write_string
    (import (scheme base) (scheme write) (creme http))
    (define (kind thunk) (guard (e ((http-failure? e) (list (http-failure-kind e) (error-object-message e)))) (thunk)))
    (define (exchange . args)
      (call-with-values (lambda () (apply http-exchange args))
        (lambda (status headers body) (list status headers (utf8->string body)))))
    #{src}
    SCHEME
end

# A server on a free port of 127.0.0.1: its one connection's request (up to the blank line, and `body` bytes more)
# goes into `seen`, then the block answers.
private def serve(seen : Channel(String), body : Int32 = 0, &answer : TCPSocket ->) : Int32
  server = TCPServer.new("127.0.0.1", 0)
  port = server.local_address.port
  spawn do
    client = server.accept
    begin
      request = String.build do |text|
        while (line = client.gets(chomp: false)) && line != "\r\n"
          text << line
        end
        text << client.read_string(body) if body > 0
      end
      seen.send(request)
      answer.call(client)
    rescue
      # the client's side of each example says what went wrong
    ensure
      client.close rescue nil
    end
  ensure
    server.close
  end
  port
end

describe "(creme http)'s http-exchange" do
  it "sends one request and reads the answer: status, headers in order, body as bytes" do
    seen = Channel(String).new(1)
    port = serve(seen) { |client| client << "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nX-Two: a\r\nContent-Length: 5\r\n\r\nhällo" }
    run(%((exchange "GET" "http://127.0.0.1:#{port}/a/b?x=1" '(("Accept" . "application/json")) #f 5 (lambda (s h) #f))))
      .should eq(%((200 (("content-type" . "text/plain") ("x-two" . "a") ("content-length" . "5")) "häll")))
    seen.receive.should eq("GET /a/b?x=1 HTTP/1.1\r\nAccept-Encoding: identity\r\nHost: 127.0.0.1:#{port}\r\n" \
                           "Accept: application/json\r\nConnection: close\r\n")
  end

  it "sends a body with its length, and reads a chunked answer" do
    seen = Channel(String).new(1)
    port = serve(seen, body: 7) { |client| client << "HTTP/1.1 201 Created\r\nTransfer-Encoding: chunked\r\n\r\n3\r\nabc\r\n2;x=y\r\nde\r\n0\r\n\r\n" }
    run(%((exchange "POST" "http://127.0.0.1:#{port}/p" '() "a=1&b=2" 5 (lambda (s h) #f))))
      .should eq(%((201 (("transfer-encoding" . "chunked")) "abcde")))
    seen.receive.should contain("Content-Length: 7\r\n")
  end

  it "returns a redirect as it is, and an error answer with its body" do
    seen = Channel(String).new(2)
    port = serve(seen) { |client| client << "HTTP/1.1 302 Found\r\nLocation: /elsewhere\r\nContent-Length: 0\r\n\r\n" }
    run(%((exchange "GET" "http://127.0.0.1:#{port}/" '() #f 5 (lambda (s h) #f))))
      .should eq(%((302 (("location" . "/elsewhere") ("content-length" . "0")) "")))
    port = serve(seen) { |client| client << "HTTP/1.1 500 Oops\r\nContent-Length: 4\r\n\r\nfail" }
    run(%((car (exchange "GET" "http://127.0.0.1:#{port}/" '() #f 5 (lambda (s h) #f))))).should eq("500")
  end

  it "says how far a failed request got" do
    closed = TCPServer.new("127.0.0.1", 0)
    refused = closed.local_address.port
    closed.close
    run(%((car (kind (lambda () (exchange "GET" "http://127.0.0.1:#{refused}/" '() #f 5 (lambda (s h) #f)))))))
      .should eq("unreachable")

    seen = Channel(String).new(3)
    silent = serve(seen) { |_client| sleep 3.seconds }
    run(%((kind (lambda () (exchange "GET" "http://127.0.0.1:#{silent}/" '() #f 1 (lambda (s h) #f))))))
      .should eq(%((timeout "timed out")))

    short = serve(seen) { |client| client << "HTTP/1.1 200 OK\r\nContent-Length: 10\r\n\r\nabc" }
    run(%((kind (lambda () (exchange "GET" "http://127.0.0.1:#{short}/" '() #f 5 (lambda (s h) #f))))))
      .should eq(%((broke "IncompleteRead(3 bytes read, 7 more expected)")))

    junk = serve(seen) { |client| client << "hello there\r\n" }
    run(%((car (kind (lambda () (exchange "GET" "http://127.0.0.1:#{junk}/" '() #f 5 (lambda (s h) #f)))))))
      .should eq("broke")
  end

  it "finds a header by its lowercased name" do
    run(%((list (http-header '(("a" . "1") ("b" . "2") ("a" . "3")) "a") (http-header '() "a")))).should eq(%(("1" #f)))
  end
end
