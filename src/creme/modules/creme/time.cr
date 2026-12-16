# ===========================================================================
# time module: Unix epoch seconds (UTC) as the sole time representation
# ===========================================================================

module Creme::Builtins::TimeLibrary
  extend self
  include Creme::BuiltinHelpers

  @[Creme::SchemeFn("current-time", min: 0, max: 0)]
  def current_time(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeFloat.new(Time.utc.to_unix_f)
  end

  @[Creme::SchemeFn("time-year", min: 1, max: 1)]
  def time_year(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeInt.new(time_from_epoch(args[0], "time-year").year.to_i64)
  end

  @[Creme::SchemeFn("time-month", min: 1, max: 1)]
  def time_month(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeInt.new(time_from_epoch(args[0], "time-month").month.to_i64)
  end

  @[Creme::SchemeFn("time-day", min: 1, max: 1)]
  def time_day(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeInt.new(time_from_epoch(args[0], "time-day").day.to_i64)
  end

  @[Creme::SchemeFn("time-hour", min: 1, max: 1)]
  def time_hour(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeInt.new(time_from_epoch(args[0], "time-hour").hour.to_i64)
  end

  @[Creme::SchemeFn("time-minute", min: 1, max: 1)]
  def time_minute(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeInt.new(time_from_epoch(args[0], "time-minute").minute.to_i64)
  end

  @[Creme::SchemeFn("time-second", min: 1, max: 1)]
  def time_second(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeInt.new(time_from_epoch(args[0], "time-second").second.to_i64)
  end

  # (time->string t format) formats in UTC; (time->string t format zone)
  # in a time zone by its IANA name ("Europe/Berlin"), daylight saving
  # included, or "local" for the machine's own zone:
  # (time->string (current-time) "%u" "Europe/Berlin") is the weekday
  # there, 1 for Monday.
  @[Creme::SchemeFn("time->string", min: 2, max: 3)]
  def time_to_string(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    t = time_from_epoch(args[0], "time->string")
    fmt = args[1]
    raise SchemeRuntimeError.new("time->string: expected string format, got #{fmt.write_string}") unless fmt.is_a?(SchemeStr)
    if zone = args[2]?
      raise SchemeRuntimeError.new("time->string: expected a zone name, got #{zone.write_string}") unless zone.is_a?(SchemeStr)
      begin
        t = t.in(zone.value == "local" ? Time::Location.local : Time::Location.load(zone.value))
      rescue Time::Location::InvalidLocationNameError | File::NotFoundError
        raise SchemeRuntimeError.new("time->string: unknown time zone #{zone.value}")
      end
    end
    SchemeStr.new(t.to_s(fmt.value))
  end

  # An ISO 8601 / RFC 3339 timestamp: a date, optionally a time ("T" or a
  # space between, seconds and fractions optional) and an offset ("Z",
  # "+01:00", "+0100"; none means UTC).
  ISO_TIME = /\A(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2})(?:[.,](\d+))?)?)?\s*(Z|[+-]\d{2}(?::?\d{2})?)?\z/i

  private def iso_time(text : String) : Time?
    m = ISO_TIME.match(text.strip) || return
    nanos = m[7]?.try { |fraction| (fraction + "000000000")[0, 9].to_i } || 0
    t = Time.utc(m[1].to_i, m[2].to_i, m[3].to_i, m[4]?.try(&.to_i) || 0, m[5]?.try(&.to_i) || 0,
      m[6]?.try(&.to_i) || 0, nanosecond: nanos)
    zone = m[8]?
    return t if zone.nil? || zone.upcase == "Z"
    digits = zone[1..].delete(':')
    offset = digits[0, 2].to_i.hours + (digits[2, 2]? || "0").to_i.minutes
    zone.starts_with?('-') ? t + offset : t - offset
  rescue ArgumentError
    nil
  end

  # (string->time text format) parses with a strftime format, in UTC;
  # (string->time text) parses an ISO 8601 timestamp. Both give epoch
  # seconds.
  @[Creme::SchemeFn("string->time", min: 1, max: 2)]
  def string_to_time(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    s = args[0]
    raise SchemeRuntimeError.new("string->time: expected string, got #{s.write_string}") unless s.is_a?(SchemeStr)
    if args.size == 1
      t = iso_time(s.value) || raise SchemeRuntimeError.new("string->time: not an ISO 8601 time: #{s.value}")
      return SchemeFloat.new(t.to_unix_f)
    end
    fmt = args[1]
    raise SchemeRuntimeError.new("string->time: expected string format, got #{fmt.write_string}") unless fmt.is_a?(SchemeStr)
    SchemeFloat.new(Time.parse(s.value, fmt.value, Time::Location::UTC).to_unix_f)
  rescue ex : Time::Format::Error
    raise SchemeRuntimeError.new("string->time: #{ex.message}")
  end

  @[Creme::SchemeFn("time-add", min: 2, max: 2)]
  def time_add(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    epoch = Creme.as_f64(args[0], "time-add")
    secs = Creme.as_f64(args[1], "time-add")
    SchemeFloat.new(epoch + secs)
  end

  @[Creme::SchemeFn("time-difference", min: 2, max: 2)]
  def time_difference(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    a = Creme.as_f64(args[0], "time-difference")
    b = Creme.as_f64(args[1], "time-difference")
    SchemeFloat.new(a - b)
  end

  private def time_from_epoch(v : SchemeValue, who : String) : Time
    epoch = Creme.as_f64(v, who)
    Time.unix_ms((epoch * 1000).to_i64).to_utc
  end
end

module Creme
  class Interpreter
    register_library ["creme", "builtin", "time"], Creme::Builtins::TimeLibrary
  end
end
