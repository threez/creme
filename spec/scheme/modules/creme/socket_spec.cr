require "../../../spec_helper"
require "socket"
require "openssl"

# spec/fixtures/tls: a self-signed certificate for localhost (DNS name only), for these specs alone.
private TLS_DIR = File.expand_path("../../../fixtures/tls", __DIR__)
private CA      = "#{TLS_DIR}/localhost.crt"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme socket)) #{src}").write_string
end

private def tls_server(io : IO) : OpenSSL::SSL::Socket::Server
  context = OpenSSL::SSL::Context::Server.new
  context.certificate_chain = CA
  context.private_key = "#{TLS_DIR}/localhost.key"
  OpenSSL::SSL::Socket::Server.new(io, context, sync_close: true)
end

# A server on a free port of 127.0.0.1 that hands its one connection to the block.
private def serve(&handler : TCPSocket ->) : Int32
  server = TCPServer.new("127.0.0.1", 0)
  port = server.local_address.port
  spawn do
    client = server.accept
    begin
      handler.call(client)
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

describe "(creme socket)" do
  it "talks to a plain server: lines, exact byte counts, the end" do
    port = serve do |io|
      io.gets
      io << "* OK hello\r\n{5}\r\nabcdeTAIL\r\n"
      io.flush
    end
    w(<<-SCM).should eq(%(("* OK hello\\r\\n" "{5}\\r\\n" "abcde" "TAIL\\r\\n" #t)))
      (let ((c (socket-connect "127.0.0.1" #{port} 'timeout 5)))
        (socket-write c "HELLO\\r\\n")
        (let* ((a (utf8->string (socket-read-line c)))
               (b (utf8->string (socket-read-line c)))
               (d (utf8->string (socket-read-bytes c 5)))
               (e (utf8->string (socket-read-line c)))
               (f (eof-object? (socket-read-line c))))
          (socket-close! c)
          (list a b d e f)))
      SCM
  end

  it "speaks TLS from the start, checking the certificate against the given CAs" do
    port = serve do |io|
      tls = tls_server(io)
      line = tls.gets || ""
      tls << "got " << line << "\n"
      tls.flush
    end
    w(<<-SCM).should eq(%(("got ping" #t)))
      (let ((c (socket-connect "localhost" #{port} 'tls #t 'ca-file "#{CA}" 'timeout 5)))
        (socket-write c (string->utf8 "ping\\n"))
        (let ((line (utf8->string (socket-read-line c))))
          (list (substring line 0 (- (string-length line) 1)) (socket-tls? c))))
      SCM
  end

  it "starts TLS on a plain connection (STARTTLS), and its ports follow" do
    port = serve do |io|
      io << "220 ready\r\n"
      io.flush
      io.gets
      io << "220 go ahead\r\n"
      io.flush
      tls = tls_server(io)
      tls << "250 secret\r\n"
      tls.flush
    end
    w(<<-SCM).should eq(%(("220 ready\\r\\n" "220 go ahead\\r\\n" #f #t 50)))
      (let* ((c (socket-connect "localhost" #{port} 'timeout 5))
             (in (socket-input-port c))
             (a (utf8->string (socket-read-line c))))
        (socket-write c "STARTTLS\\r\\n")
        (let* ((b (utf8->string (socket-read-line c)))
               (before (socket-tls? c)))
          (socket-start-tls! c 'ca-file "#{CA}")
          (list a b before (socket-tls? c) (read-u8 in))))
      SCM
  end

  it "refuses a certificate the CAs do not vouch for, or one for another name" do
    port = serve { |io| tls_server(io) }
    w(%((guard (e ((socket-error? e) (socket-error-kind e))) (socket-connect "localhost" #{port} 'tls #t 'timeout 5))))
      .should eq("tls")
    port = serve { |io| tls_server(io) }
    w(%((guard (e ((socket-error? e) (socket-error-kind e))) (socket-connect "127.0.0.1" #{port} 'tls #t 'ca-file "#{CA}" 'timeout 5))))
      .should eq("tls")
  end

  it "says why: a refused connection, a timeout" do
    closed = TCPServer.new("127.0.0.1", 0)
    port = closed.local_address.port
    closed.close
    w(%((guard (e ((socket-error? e) (socket-error-kind e))) (socket-connect "127.0.0.1" #{port} 'timeout 5))))
      .should eq("connect")
    port = serve { |_io| sleep 2.seconds }
    w(<<-SCM).should eq(%((timeout #t)))
      (let ((c (socket-connect "127.0.0.1" #{port} 'timeout 0.2)))
        (guard (e ((socket-error? e) (list (socket-error-kind e) (error-object? e))))
          (socket-read-line c)))
      SCM
  end

  it "times out a read on a TLS connection too, and a timeout can be changed" do
    port = serve do |io|
      tls = tls_server(io)
      sleep 1.seconds
      tls << "late\n"
      tls.flush
      sleep 1.seconds
    end
    w(<<-SCM).should eq(%((timeout "late\\n")))
      (let ((c (socket-connect "localhost" #{port} 'tls #t 'ca-file "#{CA}" 'timeout 0.2)))
        (let ((first (guard (e ((socket-error? e) (socket-error-kind e))) (socket-read-line c))))
          (socket-set-timeout! c 5)
          (list first (utf8->string (socket-read-line c)))))
      SCM
  end

  it "is a socket" do
    w(%((list (socket? 1) (socket? (socket-connect "127.0.0.1" #{serve(&.gets)} 'timeout 5))))).should eq("(#f #t)")
  end
end
