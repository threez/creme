require "../../../spec_helper"
require "socket"
require "openssl"
require "base64"

# The SMTP server of these examples is a script in a fiber of this process; TLS with spec/fixtures/tls's
# self-signed certificate for localhost.
private TLS_DIR = File.expand_path("../../../fixtures/tls", __DIR__)
private CA      = "#{TLS_DIR}/localhost.crt"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme smtp)) #{src}").write_string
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

private def say(io : IO, text : String) : Nil
  io << text.gsub("\n", "\r\n")
  io.flush
end

# Answers commands until QUIT; `got` keeps each line (AUTH decoded), and the DATA as one string.
private def converse(io : IO, got : Array(String), ehlo : String, &answer : String -> String?) : Nil
  while line = io.gets
    if line.starts_with?("AUTH PLAIN ")
      got << "AUTH PLAIN " + String.new(Base64.decode(line[11..])).gsub('\0', '|')
    else
      got << line
    end
    case line
    when /^EHLO/ then say(io, ehlo)
    when "QUIT"
      say(io, "221 bye\n")
      break
    when "DATA"
      say(io, "354 go on\n")
      data = String.build do |b|
        while (l = io.gets(chomp: false)) && l != ".\r\n"
          b << l
        end
      end
      got << data
      say(io, answer.call("message") || "250 queued as 1\n")
    else
      say(io, answer.call(line) || "250 ok\n")
    end
  end
end

describe "(creme smtp)" do
  it "starts TLS, logs in and sends a message, dot-stuffed with CRLF line ends" do
    got = [] of String
    port = serve do |io|
      say(io, "220 mail.example ESMTP\n")
      io.gets
      say(io, "250-mail.example\n250-STARTTLS\n250 8BITMIME\n")
      io.gets
      say(io, "220 go ahead\n")
      s = tls_server(io)
      converse(s, got, "250-mail.example\n250-AUTH PLAIN LOGIN\n250 SIZE 10000\n") do |line|
        case line
        when /^AUTH/       then "235 2.7.0 accepted\n"
        when /^RCPT TO:<c/ then "550 5.1.1 no such user\n"
        end
      end
    end
    w(<<-SCM).should eq(%(((("AUTH" "PLAIN" "LOGIN") ("SIZE" "10000")) #t (("c@z.example" 550 . "5.1.1 no such user")))))
      (let* ((s (smtp-connect "localhost" #{port} 'ca-file "#{CA}" 'timeout 5 'helo "client.example"))
             (ext (smtp-extensions s))
             (login (smtp-login s "anna" "secret"))
             (refused (smtp-send s "anna@x.example" '("b@y.example" "c@z.example")
                                 "Subject: Grüße\\n\\n.leading dot\\nlast line")))
        (smtp-quit s)
        (list ext login refused))
      SCM
    got.should eq(["EHLO client.example", "AUTH PLAIN |anna|secret", "MAIL FROM:<anna@x.example> SIZE=46",
                   "RCPT TO:<b@y.example>", "RCPT TO:<c@z.example>", "DATA",
                   "Subject: Grüße\r\n\r\n..leading dot\r\nlast line\r\n", "QUIT"])
  end

  it "speaks implicit TLS and tries AUTH LOGIN when PLAIN is refused" do
    got = [] of String
    port = serve do |io|
      s = tls_server(io)
      say(s, "220 mail.example ESMTP\n")
      converse(s, got, "250-mail.example\n250 AUTH LOGIN PLAIN\n") do |line|
        case line
        when /^AUTH PLAIN/  then "535 5.7.8 no\n"
        when /^AUTH LOGIN / then "334 UGFzc3dvcmQ6\n"
        when "c2VjcmV0"     then "235 ok\n"
        end
      end
    end
    w(<<-SCM).should eq("#t")
      (let* ((s (smtp-connect "localhost" #{port} 'tls #t 'ca-file "#{CA}" 'timeout 5))
             (ok (smtp-login s "anna" "secret")))
        (smtp-quit s)
        ok)
      SCM
    got.should eq(["EHLO localhost", "AUTH PLAIN |anna|secret", "AUTH LOGIN YW5uYQ==", "c2VjcmV0", "QUIT"])
  end

  it "raises smtp errors with a kind, the code and the server's text" do
    got = [] of String
    port = serve do |io|
      say(io, "220 hi\n")
      converse(io, got, "250-mail.example\n250 AUTH PLAIN\n") do |line|
        case line
        when /^AUTH/           then "535-5.7.8 Authentication\n535 credentials invalid\n"
        when /^MAIL FROM:<bad/ then "553 5.1.8 sender refused\n"
        when /^RCPT/           then "550 5.1.1 unknown\n"
        end
      end
    end
    w(<<-SCM).should eq(%(((auth 535 "5.7.8 Authentication\\ncredentials invalid") (sender 553 "5.1.8 sender refused") (recipients 550 "5.1.1 unknown" ("b@y.example" 550 . "5.1.1 unknown")))))
      (define (try thunk)
        (guard (e ((smtp-error? e)
                   (append (list (smtp-error-kind e) (smtp-error-code e) (smtp-error-message e)) (smtp-error-refused e))))
          (thunk)))
      (let* ((s (smtp-connect "127.0.0.1" #{port} 'tls 'none 'timeout 5))
             (r (list (try (lambda () (smtp-login s "a" "b")))
                      (try (lambda () (smtp-send s "bad@x.example" '("b@y.example") "x")))
                      (try (lambda () (smtp-send s "a@x.example" '("b@y.example") "x"))))))
        (smtp-quit s)
        r)
      SCM

    no_tls = serve do |io|
      say(io, "220 hi\n")
      io.gets
      say(io, "250-mail.example\n250 AUTH PLAIN\n")
      io.gets
    end
    w(<<-SCM).should eq(%((tls "the server does not offer STARTTLS")))
      (guard (e ((smtp-error? e) (list (smtp-error-kind e) (smtp-error-message e))))
        (smtp-connect "127.0.0.1" #{no_tls} 'timeout 5))
      SCM

    busy = serve { |io| say(io, "554 5.3.2 too busy\n") }
    w(<<-SCM).should eq(%((refused 554)))
      (guard (e ((smtp-error? e) (list (smtp-error-kind e) (smtp-error-code e))))
        (smtp-connect "127.0.0.1" #{busy} 'timeout 5))
      SCM
  end
end
