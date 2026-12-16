require "../../../spec_helper"
require "socket"
require "openssl"

# The IMAP server of these examples is a script in a fiber of this process; TLS with spec/fixtures/tls's
# self-signed certificate for localhost.
private TLS_DIR = File.expand_path("../../../fixtures/tls", __DIR__)
private CA      = "#{TLS_DIR}/localhost.crt"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme imap)) #{src}").write_string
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

# Reads commands until LOGOUT or the end; the block answers each (tag, command), the lines are kept in `got`.
private def commands(io : IO, got : Array(String), &answer : String, String ->) : Nil
  while line = io.gets
    got << line
    tag, command = line.split(" ", 2)
    if command == "LOGOUT"
      say(io, "* BYE bye\n#{tag} OK bye\n")
      break
    end
    answer.call(tag, command)
  end
end

describe "(creme imap)" do
  it "logs in over TLS, lists, examines and fetches a literal" do
    got = [] of String
    port = serve do |io|
      s = tls_server(io)
      say(s, "* OK [CAPABILITY IMAP4rev1 IDLE LITERAL+] ready\n")
      commands(s, got) do |tag, command|
        case command
        when /^LOGIN/ then say(s, "#{tag} OK [CAPABILITY IMAP4rev1 IDLE MOVE] Logged in\n")
        when /^LIST/
          say(s, %(* LIST (\\HasNoChildren) "." INBOX\n* LIST (\\HasNoChildren \\Junk) "." "Spam &AOQ-"\n) +
                 %(* LIST () "." {11}\nProjekt {x}\n#{tag} OK done\n))
        when /^EXAMINE/ then say(s, "* 2 EXISTS\n* OK [UIDVALIDITY 42] ok\n* OK [UIDNEXT 7] ok\n#{tag} OK [READ-ONLY] done\n")
        when /^UID FETCH/
          s << "* 1 FETCH (UID 5 BODY[] {12}\r\nhello\r\nworld FLAGS (\\Seen))\r\n#{tag} OK done\r\n"
          s.flush
        else say(s, "#{tag} BAD what\n")
        end
      end
    end
    w(<<-SCM).should eq(%((("IMAP4REV1" "IDLE" "LITERAL+") ("IMAP4REV1" "IDLE" "MOVE") (("INBOX" ("\\\\HasNoChildren") ".") ("Spam ä" ("\\\\HasNoChildren" "\\\\Junk") ".") ("Projekt {x}" () ".")) "Spam ä" "OK" ("2") ("42") ("7") "" (("1 (UID 5 BODY[] {12}" . "hello\\r\\nworld") " FLAGS (\\\\Seen))"))))
      (let* ((s (imap-connect "localhost" #{port} 'ca-file "#{CA}" 'timeout 5))
             (caps0 (imap-capabilities s))
             (login (imap-login s "anna@x.example" "se\\"cret"))
             (caps1 (imap-capabilities s))
             (entries (imap-list-entries (imap-command s "LIST \\"\\" *")))
             (ex (imap-select s "INBOX" 'read-only #t))
             (f (imap-command s "UID FETCH 5 (BODY[] FLAGS)")))
        (imap-logout s)
        (list caps0 caps1 entries (imap-special-use entries "\\\\junk") (imap-status ex) (imap-data ex "EXISTS")
              (imap-data ex "UIDVALIDITY") (imap-data ex "UIDNEXT") (imap-code (imap-text ex) "READ-ONLY")
              (imap-data f "FETCH")))
      SCM
    got.should eq([%(a1 LOGIN anna@x.example "se\\"cret"), %(a2 LIST "" *), %(a3 EXAMINE "INBOX"),
                   "a4 UID FETCH 5 (BODY[] FLAGS)", "a5 LOGOUT"])
  end

  it "sends literals after the server's go-ahead: a password with non-ASCII text, APPEND" do
    got = [] of String
    port = serve do |io|
      say(io, "* OK ready\n")
      commands(io, got) do |tag, command|
        if command =~ /\{(\d+)\}$/ && !command.includes?("Nope")
          say(io, "+ go ahead\n")
          bytes = Bytes.new($1.to_i)
          io.read_fully(bytes)
          got << String.new(bytes)
          io.gets
        end
        case command
        when /^CAPABILITY/    then say(io, "* CAPABILITY IMAP4rev1 UIDPLUS\n#{tag} OK done\n")
        when /^APPEND "Nope"/ then say(io, "#{tag} NO [TRYCREATE] no such mailbox\n")
        else                       say(io, "#{tag} OK [APPENDUID 1 9] done\n")
        end
      end
    end
    w(<<-SCM).should eq(%((("UIDPLUS" "IMAP4REV1") "1 9" "")))
      (let* ((s (imap-connect "127.0.0.1" #{port} 'tls #f 'timeout 5))
             (login (imap-login s "anna" "pässwort"))
             (caps (imap-capabilities s))
             (r (imap-append s "Entwürfe" '("\\\\Seen") #f (string->utf8 "Subject: x\\n\\nline\\n")))
             (no (imap-command s "APPEND \\"Nope\\" (\\\\Seen)" 'literal "x")))
        (imap-logout s)
        (list (reverse caps) (imap-code (imap-text r) "APPENDUID") (imap-code (imap-text no) "TRYCREATE")))
      SCM
    got.should eq(["a1 LOGIN anna {9}", "pässwort", "a2 CAPABILITY", %(a3 APPEND "Entw&APw-rfe" (\\Seen) {20}),
                   "Subject: x\r\n\r\nline\r\n", %(a4 APPEND "Nope" (\\Seen) {1}), "a5 LOGOUT"])
  end

  it "idles until new mail, until the time is up, and says when IDLE is refused" do
    got = [] of String
    port = serve do |io|
      say(io, "* OK ready\n")
      commands(io, got) do |tag, command|
        case command
        when /^LOGIN/ then say(io, "#{tag} OK done\n")
        when "IDLE"
          if got.count("DONE") == 2
            say(io, "#{tag} NO not now\n")
          else
            say(io, "+ idling\n")
            say(io, "* 3 EXPUNGE\n* 4 EXISTS\n") if got.count("DONE") == 0
            got << (io.gets || "")
            say(io, "#{tag} OK done\n")
          end
        end
      end
    end
    w(<<-SCM).should eq(%(((until (("* 3 EXPUNGE") ("* 4 EXISTS"))) (timeout ()) (refused "NO not now"))))
      (let ((s (imap-connect "127.0.0.1" #{port} 'tls #f 'timeout 5)))
        (imap-login s "anna" "pw")
        (let*-values (((why1 got1) (imap-idle s 5))
                      ((why2 got2) (imap-idle s 0.3))
                      ((why3 r3) (imap-idle s 5)))
          (imap-logout s)
          (list (list why1 got1) (list why2 got2) (list why3 (string-append (imap-status r3) " " (imap-text r3))))))
      SCM
    got.should eq(["a1 LOGIN anna \"pw\"", "a2 IDLE", "DONE", "a3 IDLE", "DONE", "a4 IDLE", "a5 LOGOUT"])
  end

  it "idles in steps: start, wait with a timeout, done" do
    got = [] of String
    port = serve do |io|
      say(io, "* OK ready\n")
      commands(io, got) do |tag, command|
        case command
        when /^LOGIN/ then say(io, "#{tag} OK done\n")
        when "IDLE"
          say(io, "+ idling\n")
          sleep 0.5.seconds
          say(io, "* 5 EXISTS\n")
          got << (io.gets || "")
          say(io, "* 5 FETCH (FLAGS (\\Seen))\n#{tag} OK done\n")
        end
      end
    end
    w(<<-SCM).should eq(%((#t () (("* 5 EXISTS")) (("* 5 FETCH (FLAGS (\\\\Seen))")))))
      (let* ((s (imap-connect "127.0.0.1" #{port} 'tls #f 'timeout 5))
             (login (imap-login s "anna" "pw"))
             (start (imap-idle-start s))
             (none (imap-idle-wait s 0.1))
             (mail (imap-idle-wait s 5))
             (done (imap-idle-done s)))
        (imap-logout s)
        (list start none mail done))
      SCM
    got.should eq(["a1 LOGIN anna \"pw\"", "a2 IDLE", "DONE", "a3 LOGOUT"])
  end

  it "raises imap errors with a kind: refused logins, BYE, a closed connection" do
    port = serve do |io|
      say(io, "* OK ready\n")
      while line = io.gets
        tag, command = line.split(" ", 2)
        case command
        when /LOGIN a/ then say(io, "#{tag} NO [AUTHENTICATIONFAILED] Authentication failed.\n")
        when /LOGIN b/ then say(io, "#{tag} BAD [CLIENTBUG] syntax\n")
        when /LOGIN/   then say(io, "#{tag} OK done\n")
        else
          say(io, "* BYE shutting down\n")
          break
        end
      end
    end
    w(<<-SCM).should eq(%(((auth "[AUTHENTICATIONFAILED] Authentication failed.") (bad "[CLIENTBUG] syntax") "OK" (bye "shutting down"))))
      (define (try thunk) (guard (e ((imap-error? e) (list (imap-error-kind e) (imap-error-message e)))) (thunk)))
      (let ((s (imap-connect "127.0.0.1" #{port} 'tls #f 'timeout 5)))
        (list (try (lambda () (imap-login s "a" "pw")))
              (try (lambda () (imap-login s "b" "pw")))
              (imap-status (imap-login s "c" "pw"))
              (try (lambda () (imap-command s "NOOP")))))
      SCM

    closing = serve do |io|
      say(io, "* OK ready\n")
      io.gets
    end
    w(<<-SCM).should eq("closed")
      (guard (e ((imap-error? e) (imap-error-kind e)))
        (imap-command (imap-connect "127.0.0.1" #{closing} 'tls #f 'timeout 5) "NOOP"))
      SCM

    goodbye = serve { |io| say(io, "* BYE too busy\n") }
    w(<<-SCM).should eq(%((bye "too busy")))
      (guard (e ((imap-error? e) (list (imap-error-kind e) (imap-error-message e))))
        (imap-connect "127.0.0.1" #{goodbye} 'tls #f 'timeout 5))
      SCM

    untrusted = serve { |io| tls_server(io).gets }
    w(<<-SCM).should eq("tls")
      (guard (e ((imap-error? e) (imap-error-kind e))) (imap-connect "localhost" #{untrusted} 'timeout 5))
      SCM
  end

  it "upgrades a plain connection with STARTTLS" do
    port = serve do |io|
      say(io, "* OK [CAPABILITY IMAP4rev1 STARTTLS LOGINDISABLED] ready\n")
      line = io.gets || ""
      say(io, "#{line.split(" ").first} OK begin TLS\n")
      s = tls_server(io)
      while line = s.gets
        tag = line.split(" ").first
        if line.includes?("CAPABILITY")
          say(s, "* CAPABILITY IMAP4rev1 IDLE\n#{tag} OK done\n")
        else
          say(s, "* BYE bye\n#{tag} OK bye\n")
          break
        end
      end
    end
    w(<<-SCM).should eq(%(("IMAP4REV1" "IDLE")))
      (let* ((s (imap-connect "localhost" #{port} 'starttls #t 'ca-file "#{CA}" 'timeout 5))
             (caps (imap-capabilities s)))
        (imap-logout s)
        caps)
      SCM
  end

  it "writes and reads mailbox names" do
    w(<<-SCM).should eq(%(("Entw&APw-rfe" "Entwürfe" "&ZeVnLIqe-" "日本語" "A&-B" "A&B" "&Jjo-!" "&AA-" "\\"Sp\\\\\\\\am \\\\\\"x\\\\\\"\\"" "INBOX" "\\"a b\\"" "\\"\\"")))
      (list (imap-utf7-encode "Entwürfe") (imap-utf7-decode "Entw&APw-rfe")
            (imap-utf7-encode "日本語") (imap-utf7-decode "&ZeVnLIqe-")
            (imap-utf7-encode "A&B") (imap-utf7-decode "A&-B")
            (imap-utf7-encode "☺!") (imap-utf7-decode "&AA-")
            (imap-mailbox "Sp\\\\am \\"x\\"") (imap-astring "INBOX") (imap-astring "a b") (imap-astring ""))
      SCM
  end

  it "writes internal dates" do
    w(%((import (creme regex)) (regexp-matches? (regexp "^[0-9]{2}-[A-Z][a-z]{2}-[0-9]{4} [0-9]{2}:[0-9]{2}:[0-9]{2} [+-][0-9]{4}\\\\z") (imap-internal-date 1797000000)))).should eq("#t")
  end
end
