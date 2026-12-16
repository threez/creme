# ===========================================================================
# socket module: TCP connections, with TLS, for (creme socket)
#
# A connection is a box around SocketConnection: the TCP socket and the IO
# reads and writes go through (the TCP socket itself, or the TLS socket on
# top of it once TLS is on). Its two binary ports follow that IO, so a port
# taken before STARTTLS reads the TLS stream after it.
#
# Failures are not raised here: they come back as #(socket-error kind
# message), which (creme socket) raises as an error object with that kind,
# so a script tells a timeout from a refused connection without reading
# messages. Kinds: connect (refused, unreachable, unknown host), timeout,
# tls (handshake or certificate), closed (EOF where data was due), io.
# ===========================================================================

require "socket"
require "openssl"

module Creme
  class SocketConnection
    getter host : String
    getter tcp : TCPSocket
    getter io : IO
    getter input : SchemePort
    getter output : SchemePort

    def initialize(@host : String, @tcp : TCPSocket, @io : IO)
      @input = SchemePort.new(@io, true, false, true)
      @output = SchemePort.new(@io, false, true, true)
    end

    def tls? : Bool
      @io.is_a?(OpenSSL::SSL::Socket)
    end

    def upgrade(io : IO) : Nil
      @io = io
      @input.io = io
      @output.io = io
    end
  end
end

module Creme::Builtins::SocketLibrary
  extend self
  include Creme::BuiltinHelpers

  TAG = "socket"

  # (%socket-connect host port tls? timeout-or-#f ca-file-or-#f)
  @[Creme::SchemeFn("%socket-connect", min: 5, max: 5)]
  def socket_connect(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    host = string_arg(args[0], "socket-connect")
    port = int_arg(args[1], "socket-connect").to_i
    timeout = seconds(args[3], "socket-connect")
    ca_file = optional_string(args[4], "socket-connect")
    failure = rescuing("connect") do
      tcp = TCPSocket.new(host, port, connect_timeout: timeout)
      tcp.read_timeout = timeout
      tcp.write_timeout = timeout
      conn = SocketConnection.new(host, tcp, tcp)
      if truthy?(args[2])
        begin
          conn.upgrade(tls_client(tcp, host, ca_file))
        rescue ex
          tcp.close rescue nil
          raise ex
        end
      end
      return SchemeBox.new(TAG, conn, "#<socket #{host}:#{port}>")
    end
    failure
  end

  # (%socket-start-tls conn ca-file-or-#f): TLS on an open plain connection (STARTTLS).
  @[Creme::SchemeFn("%socket-start-tls", min: 2, max: 2)]
  def socket_start_tls(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    conn = connection(args[0], "socket-start-tls")
    raise SchemeRuntimeError.new("socket-start-tls: TLS is already on") if conn.tls?
    ca_file = optional_string(args[1], "socket-start-tls")
    failure = rescuing("tls") do
      conn.upgrade(tls_client(conn.tcp, conn.host, ca_file))
      return TRUE
    end
    failure
  end

  # (%socket-read-line conn limit) -> the next line as a bytevector, its line
  # break included; at most limit bytes; the eof object at the end.
  @[Creme::SchemeFn("%socket-read-line", min: 2, max: 2)]
  def socket_read_line(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    conn = connection(args[0], "socket-read-line")
    limit = int_arg(args[1], "socket-read-line").to_i
    failure = rescuing("io") do
      line = conn.io.gets('\n', limit)
      return line ? SchemeBlob.new(line.to_slice.dup) : EOF
    end
    failure
  end

  # (%socket-read-bytes conn n) -> n bytes, fewer only at the end, the eof
  # object when nothing is left.
  @[Creme::SchemeFn("%socket-read-bytes", min: 2, max: 2)]
  def socket_read_bytes(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    conn = connection(args[0], "socket-read-bytes")
    n = int_arg(args[1], "socket-read-bytes").to_i
    failure = rescuing("io") do
      buf = Bytes.new(n)
      got = 0
      while got < n
        count = conn.io.read(buf[got..])
        break if count == 0
        got += count
      end
      return EOF if got == 0 && n > 0
      return SchemeBlob.new(buf[0, got])
    end
    failure
  end

  # (%socket-write conn bytevector-or-string): writes and flushes.
  @[Creme::SchemeFn("%socket-write", min: 2, max: 2)]
  def socket_write(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    conn = connection(args[0], "socket-write")
    data = case v = args[1]
           when SchemeBlob then v.value
           when SchemeStr  then v.value.to_slice
           else                 raise SchemeRuntimeError.new("socket-write: expected a bytevector or string, got #{v.write_string}")
           end
    failure = rescuing("io") do
      conn.io.write(data)
      conn.io.flush
      return TRUE
    end
    failure
  end

  # (%socket-set-timeout conn seconds-or-#f): the read and write timeout from now on.
  @[Creme::SchemeFn("%socket-set-timeout", min: 2, max: 2)]
  def socket_set_timeout(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    conn = connection(args[0], "socket-set-timeout")
    timeout = seconds(args[1], "socket-set-timeout")
    conn.tcp.read_timeout = timeout
    conn.tcp.write_timeout = timeout
    TRUE
  end

  @[Creme::SchemeFn("%socket-close", min: 1, max: 1)]
  def socket_close(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    conn = connection(args[0], "socket-close")
    conn.io.close rescue nil
    conn.tcp.close rescue nil
    conn.input.closed = true
    conn.output.closed = true
    TRUE
  end

  @[Creme::SchemeFn("%socket-ports", min: 1, max: 1)]
  def socket_ports(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    conn = connection(args[0], "socket-ports")
    Cons.new(conn.input, conn.output)
  end

  @[Creme::SchemeFn("%socket-tls?", min: 1, max: 1)]
  def socket_tls_p(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeBool.of(connection(args[0], "socket-tls?").tls?)
  end

  @[Creme::SchemeFn("socket?", min: 1, max: 1)]
  def socket_p(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    v = args[0]
    SchemeBool.of(v.is_a?(SchemeBox) && v.tag == TAG)
  end

  # The host's name is checked against the certificate (and sent for SNI); the
  # system's CAs are trusted, or only ca_file's when one is given.
  private def tls_client(tcp : TCPSocket, host : String, ca_file : String?) : OpenSSL::SSL::Socket::Client
    context = OpenSSL::SSL::Context::Client.new
    if ca_file
      raise OpenSSL::Error.new("CA file not found: #{ca_file}") unless File.file?(ca_file)
      context.ca_certificates = ca_file
    end
    OpenSSL::SSL::Socket::Client.new(tcp, context: context, sync_close: true, hostname: host)
  end

  # Runs the block; any failure becomes #(socket-error kind message), `default`
  # being the kind of one that is not a timeout, a refused connection or TLS.
  private def rescuing(default : String, &) : SchemeValue
    yield
    raise "unreachable"
  rescue ex : IO::TimeoutError
    failure("timeout", ex)
  rescue ex : Socket::ConnectError | Socket::Addrinfo::Error
    failure("connect", ex)
  rescue ex : OpenSSL::SSL::Error | OpenSSL::Error
    failure("tls", ex)
  rescue ex : IO::EOFError
    failure("closed", ex)
  rescue ex : IO::Error | Socket::Error
    failure(default == "connect" ? "connect" : "io", ex)
  end

  private def failure(kind : String, ex : Exception) : SchemeValue
    SchemeVector.new([SchemeSym.of("socket-error"), SchemeSym.of(kind),
                      SchemeStr.new(ex.message || ex.class.name)] of SchemeValue)
  end

  private def connection(v : SchemeValue, who : String) : SocketConnection
    raise SchemeRuntimeError.new("#{who}: expected a socket, got #{v.write_string}") unless v.is_a?(SchemeBox) && v.tag == TAG
    v.get(SocketConnection)
  end

  private def seconds(v : SchemeValue, who : String) : Time::Span?
    return if v == FALSE
    Creme.as_f64(v, who).seconds
  end

  private def optional_string(v : SchemeValue, who : String) : String?
    v == FALSE ? nil : string_arg(v, who)
  end

  private def truthy?(v : SchemeValue) : Bool
    v != FALSE
  end
end

module Creme
  class Interpreter
    register_library ["creme", "builtin", "socket"], Creme::Builtins::SocketLibrary
  end
end
