# ===========================================================================
# string module: extended string operations (core unqualified builtins
# already provide string-append, string-length, substring, etc.)
# ===========================================================================

module Creme::Builtins::StringLibrary
  extend self
  include Creme::BuiltinHelpers

  @[Creme::SchemeFn("string-upcase", min: 1, max: 1)]
  def string_upcase(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeStr.new(string_ext_arg(args[0], "string-upcase").upcase)
  end

  @[Creme::SchemeFn("string-downcase", min: 1, max: 1)]
  def string_downcase(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeStr.new(string_ext_arg(args[0], "string-downcase").downcase)
  end

  @[Creme::SchemeFn("string-trim", min: 1, max: 1)]
  def string_trim(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeStr.new(string_ext_arg(args[0], "string-trim").strip)
  end

  # (string-trim-left s) / (string-trim-right s): s without whitespace at its
  # start / its end (string-trim's whitespace: Crystal's Char#whitespace?).
  @[Creme::SchemeFn("string-trim-left", min: 1, max: 1)]
  def string_trim_left(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeStr.new(string_ext_arg(args[0], "string-trim-left").lstrip)
  end

  @[Creme::SchemeFn("string-trim-right", min: 1, max: 1)]
  def string_trim_right(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeStr.new(string_ext_arg(args[0], "string-trim-right").rstrip)
  end

  @[Creme::SchemeFn("string-reverse", min: 1, max: 1)]
  def string_reverse(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeStr.new(string_ext_arg(args[0], "string-reverse").reverse)
  end

  @[Creme::SchemeFn("string-split", min: 2, max: 2)]
  def string_split(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    s = string_ext_arg(args[0], "string-split")
    sep = string_ext_arg(args[1], "string-split")
    Creme.a_to_list(s.split(sep).map { |x| SchemeStr.new(x).as(SchemeValue) })
  end

  @[Creme::SchemeFn("string-join", min: 2, max: 2)]
  def string_join(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    elems = Creme.list_to_a(args[0])
    sep = string_ext_arg(args[1], "string-join")
    strs = elems.map do |e|
      raise SchemeRuntimeError.new("string-join: expected list of strings, got #{e.write_string}") unless e.is_a?(SchemeStr)
      e.value
    end
    SchemeStr.new(strs.join(sep))
  end

  @[Creme::SchemeFn("string-replace", min: 3, max: 3)]
  def string_replace(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    s = string_ext_arg(args[0], "string-replace")
    from = string_ext_arg(args[1], "string-replace")
    to = string_ext_arg(args[2], "string-replace")
    SchemeStr.new(s.gsub(from, to))
  end

  # (string-translate s pairs) -> s with every occurrence of each pairs'
  # char replaced by its paired string, all substitutions found in a
  # SINGLE native pass over s (Crystal's String#gsub(Hash(Char, String))) --
  # unlike chaining N string-replace calls (each its own full O(n) native
  # scan/copy), this scans/copies s once regardless of how many
  # replacements pairs holds. pairs is an alist of (char . string), e.g.
  # '((#\& . "&amp;") (#\< . "&lt;")).
  @[Creme::SchemeFn("string-translate", min: 2, max: 2)]
  def string_translate(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    s = string_ext_arg(args[0], "string-translate")
    table = {} of Char => String
    Creme.list_to_a(args[1]).each do |pair|
      raise SchemeRuntimeError.new("string-translate: expected an alist of (char . string)") unless pair.is_a?(Cons)
      key = pair.car
      val = pair.cdr
      raise SchemeRuntimeError.new("string-translate: expected an alist of (char . string)") unless key.is_a?(SchemeChar) && val.is_a?(SchemeStr)
      table[key.value] = val.value
    end
    SchemeStr.new(s.gsub(table))
  end

  @[Creme::SchemeFn("string-contains?", min: 2, max: 2)]
  def string_contains_p(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeBool.of(string_ext_arg(args[0], "string-contains?").includes?(string_ext_arg(args[1], "string-contains?")))
  end

  @[Creme::SchemeFn("string-prefix?", min: 2, max: 2)]
  def string_prefix_p(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeBool.of(string_ext_arg(args[0], "string-prefix?").starts_with?(string_ext_arg(args[1], "string-prefix?")))
  end

  @[Creme::SchemeFn("string-suffix?", min: 2, max: 2)]
  def string_suffix_p(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeBool.of(string_ext_arg(args[0], "string-suffix?").ends_with?(string_ext_arg(args[1], "string-suffix?")))
  end

  # (string-index-of s needle [start]): the index of needle's first occurrence
  # at or after start, else #f. It searches bytes from the string's cached
  # position, so a scan that calls it again from where the last match ended
  # costs the distance travelled, not the string's length.
  @[Creme::SchemeFn("string-index-of", min: 2, max: 3)]
  def string_index_of(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    s = string_ext_arg(args[0], "string-index-of")
    needle = string_ext_arg(args[1], "string-index-of")
    str = args[0].as(SchemeStr)
    start = args.size > 2 ? int_arg(args[2], "string-index-of") : 0_i64
    if start < 0 || start > s.size
      raise SchemeRuntimeError.new("string-index-of: start #{start} out of range for a string of length #{s.size}")
    end
    found = s.byte_index(needle, str.byte_index(start.to_i32))
    found ? SchemeInt.new(str.char_index(found).to_i64).as(SchemeValue) : FALSE.as(SchemeValue)
  end

  # (string-normalize-spaces s): the words of s (runs of characters that are
  # not char-whitespace?) joined by single spaces, none at either end.
  @[Creme::SchemeFn("string-normalize-spaces", min: 1, max: 1)]
  def string_normalize_spaces(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeStr.new(string_ext_arg(args[0], "string-normalize-spaces").split.join(' '))
  end

  @[Creme::SchemeFn("string-repeat", min: 2, max: 2)]
  def string_repeat(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    s = string_ext_arg(args[0], "string-repeat")
    n = args[1]
    raise SchemeRuntimeError.new("string-repeat: expected integer, got #{n.write_string}") unless n.is_a?(SchemeInt)
    raise SchemeRuntimeError.new("string-repeat: count must be non-negative") if n.value < 0
    SchemeStr.new(s * n.value)
  end

  @[Creme::SchemeFn("string-pad", min: 3, max: 3)]
  def string_pad(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    s = string_ext_arg(args[0], "string-pad")
    len = args[1]
    pad = string_ext_arg(args[2], "string-pad")
    raise SchemeRuntimeError.new("string-pad: expected integer, got #{len.write_string}") unless len.is_a?(SchemeInt)
    raise SchemeRuntimeError.new("string-pad: pad string must be exactly 1 char") unless pad.size == 1
    SchemeStr.new(s.rjust(len.value.to_i, pad[0]))
  end

  @[Creme::SchemeFn("string-pad-right", min: 3, max: 3)]
  def string_pad_right(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    s = string_ext_arg(args[0], "string-pad-right")
    len = args[1]
    pad = string_ext_arg(args[2], "string-pad-right")
    raise SchemeRuntimeError.new("string-pad-right: expected integer, got #{len.write_string}") unless len.is_a?(SchemeInt)
    raise SchemeRuntimeError.new("string-pad-right: pad string must be exactly 1 char") unless pad.size == 1
    SchemeStr.new(s.ljust(len.value.to_i, pad[0]))
  end

  # (string-take s n) -> a new string of s's first n characters, all of s when it is shorter.
  @[Creme::SchemeFn("string-take", min: 2, max: 2)]
  def string_take(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    s = string_ext_arg(args[0], "string-take")
    SchemeStr.new(s[0, take_count(args[1], "string-take")])
  end

  # (string-take-right s n) -> a new string of s's last n characters, all of s when it is shorter.
  @[Creme::SchemeFn("string-take-right", min: 2, max: 2)]
  def string_take_right(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    s = string_ext_arg(args[0], "string-take-right")
    n = take_count(args[1], "string-take-right")
    SchemeStr.new(n >= s.size ? s : s[s.size - n, n])
  end

  # (string-lines s) -> s's lines, without their line breaks: "\r\n", "\n" and "\r" each end a line. A break at
  # the end starts no further line, so "a\n" gives ("a"), "a\n\n" gives ("a" ""), and "" gives ().
  @[Creme::SchemeFn("string-lines", min: 1, max: 1)]
  def string_lines(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    s = string_ext_arg(args[0], "string-lines")
    bytes = s.to_slice
    lines = [] of SchemeValue
    start = 0
    i = 0
    while i < bytes.size
      b = bytes[i]
      if b == 10_u8 || b == 13_u8
        lines << SchemeStr.new(s.byte_slice(start, i - start))
        i += 1 if b == 13_u8 && i + 1 < bytes.size && bytes[i + 1] == 10_u8
        start = i + 1
      end
      i += 1
    end
    lines << SchemeStr.new(s.byte_slice(start)) if start < bytes.size
    Creme.a_to_list(lines)
  end

  private def take_count(v : SchemeValue, who : String) : Int32
    raise SchemeRuntimeError.new("#{who}: expected integer, got #{v.write_string}") unless v.is_a?(SchemeInt)
    raise SchemeRuntimeError.new("#{who}: count must be non-negative") if v.value < 0
    v.value.clamp(0_i64, Int32::MAX.to_i64).to_i32
  end
end

module Creme
  class Interpreter
    register_library ["creme", "builtin", "string"], Creme::Builtins::StringLibrary
  end
end
