# ===========================================================================
# bytes module: (creme bytes)' conversions between bytevectors and "byte
# strings" (one character per byte, U+0000..U+00FF), natively.
#
# The library's R7RS loops call string-set! per character, and a native
# string-set! rebuilds the string: quadratic once a byte is above 127 (a
# 4 MB mail took minutes). These do it in one pass. icecreme keeps the loops
# (modules/creme/bytes.sld's cond-expand).
# ===========================================================================

module Creme::Builtins::BytesLibrary
  extend self
  include Creme::BuiltinHelpers

  # (bytes->string bytevector) -> each byte as the character with that code.
  @[Creme::SchemeFn("bytes->string", min: 1, max: 1)]
  def bytes_to_string(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    bytes = blob_arg(args[0], "bytes->string")
    return SchemeStr.new(String.new(bytes)) if bytes.all? { |b| b < 0x80 }
    SchemeStr.new(String.build(bytes.size * 2) { |io| bytes.each { |b| io << b.unsafe_chr } })
  end

  # (string->bytes string) -> each character's code as one byte; a character
  # above U+00FF is an error.
  @[Creme::SchemeFn("string->bytes", min: 1, max: 1)]
  def string_to_bytes(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    s = string_arg(args[0], "string->bytes")
    return SchemeBlob.new(s.to_slice.dup) if s.ascii_only?
    bytes = Bytes.new(s.size)
    s.each_char_with_index do |char, index|
      raise SchemeRuntimeError.new("string->bytes: #{char.inspect} at #{index} is not a byte (above U+00FF)") if char.ord > 0xFF
      bytes[index] = char.ord.to_u8
    end
    SchemeBlob.new(bytes)
  end
end

module Creme
  class Interpreter
    register_library ["creme", "builtin", "bytes"], Creme::Builtins::BytesLibrary
  end
end
