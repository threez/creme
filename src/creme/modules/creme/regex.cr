# ===========================================================================
# regex module: pattern matching on strings (SRFI-115 naming)
# ===========================================================================

module Creme::Builtins::RegexLibrary
  extend self
  include Creme::BuiltinHelpers

  @[Creme::SchemeFn("regexp", min: 1, max: 1)]
  def regexp(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    pat = regex_str_arg(args[0], "regexp")
    SchemeBox.new("regex", Regex.new(pat), "#<regex:#{pat}>")
  rescue ex : Exception
    raise SchemeRuntimeError.new("regexp: invalid pattern '#{pat}': #{ex.message}")
  end

  @[Creme::SchemeFn("regexp-matches?", min: 2, max: 2)]
  def regexp_matches_p(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    rx = regex_arg(args[0], "regexp-matches?")
    s = regex_str_arg(args[1], "regexp-matches?")
    SchemeBool.of(jit_fallback { |opts| rx.matches?(s, options: opts) })
  end

  @[Creme::SchemeFn("regexp-search", min: 2, max: 2)]
  def regexp_search(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    rx = regex_arg(args[0], "regexp-search")
    s = regex_str_arg(args[1], "regexp-search")
    if found = jit_fallback { |opts| rx.match(s, options: opts) }
      Creme.a_to_list(found.to_a.map { |group| group ? SchemeStr.new(group).as(SchemeValue) : FALSE.as(SchemeValue) })
    else
      FALSE.as(SchemeValue)
    end
  end

  # (regexp-match-positions rx s [start]) -> where the first match at or
  # after character index start (default 0) is: a list of (start . end)
  # character indices, the whole match first, then one per group (#f for
  # a group that did not take part); #f when nothing matches.
  @[Creme::SchemeFn("regexp-match-positions", min: 2, max: 3)]
  def regexp_match_positions(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    rx = regex_arg(args[0], "regexp-match-positions")
    s = regex_str_arg(args[1], "regexp-match-positions")
    str = args[1].as(SchemeStr)
    start = args.size > 2 ? int_arg(args[2], "regexp-match-positions").to_i : 0
    raise SchemeRuntimeError.new("regexp-match-positions: start #{start} is outside the string") unless 0 <= start <= s.size
    # PCRE2 checks a subject's UTF-8 from the start offset to its end on every call, which made stepping through a
    # long string from match to match quadratic. The string keeps what one check found (SchemeStr#valid_utf8?), so
    # later calls skip it; an invalid string is left to PCRE2, which refuses it.
    utf_checked = str.valid_utf8? ? Regex::MatchOptions::NO_UTF_CHECK : Regex::MatchOptions::None
    # byte offsets both ways through the string's cached position: Regex#match(s, start) and MatchData#begin walk a
    # string past ASCII from its start, which made stepping through it from match to match quadratic
    from = str.byte_index(start)
    found = jit_fallback { |opts| rx.match_at_byte_index(s, from, options: opts | utf_checked) }
    return FALSE.as(SchemeValue) unless found
    Creme.a_to_list((0..found.group_size).map do |i|
      if found[i]?
        Cons.new(SchemeInt.new(str.char_index(found.byte_begin(i)).to_i64),
          SchemeInt.new(str.char_index(found.byte_end(i)).to_i64)).as(SchemeValue)
      else
        FALSE.as(SchemeValue)
      end
    end)
  end

  @[Creme::SchemeFn("regexp-extract", min: 2, max: 2)]
  def regexp_extract(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    rx = regex_arg(args[0], "regexp-extract")
    s = regex_str_arg(args[1], "regexp-extract")
    matches = jit_fallback do |opts|
      found_all = [] of SchemeValue
      s.scan(rx, options: opts) do |found|
        found_all << Creme.a_to_list(found.to_a.map { |group| group ? SchemeStr.new(group).as(SchemeValue) : FALSE.as(SchemeValue) })
      end
      found_all
    end
    Creme.a_to_list(matches)
  end

  @[Creme::SchemeFn("regexp-replace", min: 3, max: 3)]
  def regexp_replace(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    rx = regex_arg(args[0], "regexp-replace")
    rep = regex_str_arg(args[1], "regexp-replace")
    s = regex_str_arg(args[2], "regexp-replace")
    SchemeStr.new(jit_fallback { |opts| s.sub(rx, rep, options: opts) })
  end

  @[Creme::SchemeFn("regexp-replace-all", min: 3, max: 3)]
  def regexp_replace_all(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    rx = regex_arg(args[0], "regexp-replace-all")
    rep = regex_str_arg(args[1], "regexp-replace-all")
    s = regex_str_arg(args[2], "regexp-replace-all")
    SchemeStr.new(jit_fallback { |opts| s.gsub(rx, rep, options: opts) })
  end

  @[Creme::SchemeFn("regexp-split", min: 2, max: 2)]
  def regexp_split(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    rx = regex_arg(args[0], "regexp-split")
    s = regex_str_arg(args[1], "regexp-split")
    Creme.a_to_list(jit_fallback { |opts| s.split(rx, options: opts) }.map { |x| SchemeStr.new(x).as(SchemeValue) })
  end

  # (regexp-quote s) -> a pattern that matches s literally: a backslash before each character that has a meaning in
  # a pattern, and before whitespace (which (?x) would drop).
  @[Creme::SchemeFn("regexp-quote", min: 1, max: 1)]
  def regexp_quote(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeStr.new(Regex.escape(regex_str_arg(args[0], "regexp-quote")))
  end

  @[Creme::SchemeFn("regexp?", min: 1, max: 1)]
  def regexp_p(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    v = args[0]
    SchemeBool.of(v.is_a?(SchemeBox) && v.tag == "regex")
  end

  # PCRE2's JIT has a fixed-size stack: a repeated group over a few MB of input ends in "JIT stack limit
  # reached". Such a match runs again without the JIT, whose own match and depth limits are far larger.
  private def jit_fallback(&)
    yield Regex::MatchOptions::None
  rescue ex : Regex::Error
    raise ex unless ex.message.try(&.includes?("JIT stack limit"))
    yield Regex::MatchOptions::NO_JIT
  end

  private def regex_arg(v : SchemeValue, who : String) : Regex
    raise SchemeRuntimeError.new("#{who}: expected regex, got #{v.write_string}") unless v.is_a?(SchemeBox) && v.tag == "regex"
    v.get(Regex)
  end

  private def regex_str_arg(v : SchemeValue, who : String) : String
    raise SchemeRuntimeError.new("#{who}: expected string, got #{v.write_string}") unless v.is_a?(SchemeStr)
    v.value
  end
end

module Creme
  class Interpreter
    register_library ["creme", "builtin", "regex"], Creme::Builtins::RegexLibrary
  end
end
