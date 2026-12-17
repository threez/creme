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
    offset = digits[0, 2].to_i.hours + (digits.size > 2 ? digits[2, 2].to_i : 0).minutes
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

  # ------------------------------------------------------------------ exact instants and calendar dates
  #
  # Instants as exact integers, microseconds since 1970-01-01 UTC ("us"), for what a float of seconds cannot hold
  # exactly: ordering and storing timestamps with microseconds. Dates as days since 1970-01-01 (proleptic
  # Gregorian, any year).

  # (current-us) -> now, in microseconds.
  @[Creme::SchemeFn("current-us", min: 0, max: 0)]
  def current_us(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeInt.new(us_of(Time.utc))
  end

  # (time->us t) -> epoch seconds t (a number) in microseconds, rounded; (us->time us) -> back to seconds.
  @[Creme::SchemeFn("time->us", min: 1, max: 1)]
  def time_to_us(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    us = Creme.as_f64(args[0], "time->us") * 1_000_000
    raise SchemeRuntimeError.new("time->us: out of range: #{args[0].write_string}") unless us.finite? && us.abs < 9.2e18
    SchemeInt.new(us.round.to_i64)
  end

  @[Creme::SchemeFn("us->time", min: 1, max: 1)]
  def us_to_time(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeFloat.new(us_arg(args[0], "us->time") / 1_000_000.0)
  end

  # (iso->us text ['zone name]) -> the instant of an ISO 8601 / RFC 3339 timestamp, or #f when text is none. A date
  # (YYYY-MM-DD or YYYYMMDD), optionally "T" or a space and a time (hh, hh:mm, hh:mm:ss, colons optional, a fraction
  # after "." or "," cut to microseconds, 24:00 as the next midnight) and an offset (Z, ±hh, ±hh:mm, ±hhmm). Without
  # an offset it is a wall time in zone ("UTC" by default), resolved as Python's zoneinfo does with fold=0: of two
  # instants with that wall time the earlier, and in a gap the offset from before it.
  @[Creme::SchemeFn("iso->us", min: 1, max: 3)]
  def iso_to_us(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    text = args[0]
    raise SchemeRuntimeError.new("iso->us: expected string, got #{text.write_string}") unless text.is_a?(SchemeStr)
    location = zone_option(args[1..], "iso->us")
    us = parse_iso_us(text.value, location)
    us ? SchemeInt.new(us).as(SchemeValue) : FALSE.as(SchemeValue)
  end

  # (us->iso us ['zone name] ['digits 0|3|6|'auto] ['minutes #t]) -> "2026-12-17T08:05:00+01:00": the instant in
  # zone ("UTC" by default, written with "Z"), seconds with digits fraction digits (default 0, cut, not rounded;
  # 'auto: 6 when the instant has microseconds, else none, as Python's isoformat), or without seconds with 'minutes.
  @[Creme::SchemeFn("us->iso", min: 1, max: 7)]
  def us_to_iso(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    us = us_arg(args[0], "us->iso")
    opts = time_options(args[1..], "us->iso", %w[zone digits minutes])
    location = opts["zone"]?.try { |zone| load_zone(zone, "us->iso") } || Time::Location::UTC
    digits = opts["digits"]?.try { |value| iso_digits(value, us) } || 0_i64
    raise SchemeRuntimeError.new("us->iso: 'digits is 0, 3, 6 or 'auto") unless {0, 3, 6}.includes?(digits)
    minutes = opts["minutes"]?.try { |value| Creme.truthy?(value) } || false
    t = time_of_us(us, "us->iso").in(location)
    text = String.build do |io|
      io << t.to_s("%Y-%m-%dT%H:%M")
      unless minutes
        io << t.to_s(":%S")
        io << '.' << t.to_s("%6N")[0, digits] if digits > 0
      end
      offset = t.offset
      if location == Time::Location::UTC
        io << 'Z'
      else
        io << (offset < 0 ? '-' : '+')
        a = offset.abs
        io << (a // 3600).to_s.rjust(2, '0') << ':' << ((a % 3600) // 60).to_s.rjust(2, '0')
      end
    end
    SchemeStr.new(text)
  end

  # (us->string us format [zone]) -> as time->string, with the instant's microseconds (%6N).
  @[Creme::SchemeFn("us->string", min: 2, max: 3)]
  def us_to_string(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    us = us_arg(args[0], "us->string")
    fmt = args[1]
    raise SchemeRuntimeError.new("us->string: expected string format, got #{fmt.write_string}") unless fmt.is_a?(SchemeStr)
    t = time_of_us(us, "us->string")
    if zone = args[2]?
      raise SchemeRuntimeError.new("us->string: expected a zone name, got #{zone.write_string}") unless zone.is_a?(SchemeStr)
      t = t.in(load_zone(zone.value, "us->string"))
    end
    SchemeStr.new(t.to_s(fmt.value))
  end

  # (local->us y m d h mi s zone) -> the instant of that wall time in zone (fold=0, as iso->us). s may have a
  # fraction. An invalid date or time is an error.
  @[Creme::SchemeFn("local->us", min: 7, max: 7)]
  def local_to_us(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    y, m, d, h, mi = (0..4).map { |i| int_arg(args[i], "local->us") }
    s = Creme.as_f64(args[5], "local->us")
    zone = args[6]
    raise SchemeRuntimeError.new("local->us: expected a zone name, got #{zone.write_string}") unless zone.is_a?(SchemeStr)
    raise SchemeRuntimeError.new("local->us: no such date #{y}-#{m}-#{d}") unless valid_date?(y, m, d)
    raise SchemeRuntimeError.new("local->us: no such time #{h}:#{mi}:#{s}") unless (0..23).includes?(h) && (0..59).includes?(mi) && s >= 0 && s < 60
    wall = (days_from_civil(y, m, d) * 86400 + h * 3600 + mi * 60) * 1_000_000 + (s * 1_000_000).round.to_i64
    SchemeInt.new(resolve_wall(wall, load_zone(zone.value, "local->us")))
  end

  # (zone-valid? name) -> #t when name is a time zone this machine knows ("Europe/Berlin", "UTC", "local").
  @[Creme::SchemeFn("zone-valid?", min: 1, max: 1)]
  def zone_valid_p(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    z = args[0]
    return FALSE.as(SchemeValue) unless z.is_a?(SchemeStr)
    SchemeBool.of(!!(load_zone?(z.value)))
  end

  # (date->days y m d) -> days since 1970-01-01; (days->date n) -> (y m d). Any year, no check: (date->days 2026 2
  # 30) is March 2nd. date-valid? checks.
  @[Creme::SchemeFn("date->days", min: 3, max: 3)]
  def date_to_days(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    y, m, d = (0..2).map { |i| int_arg(args[i], "date->days") }
    SchemeInt.new(days_from_civil(y, m, d))
  end

  @[Creme::SchemeFn("days->date", min: 1, max: 1)]
  def days_to_date(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    y, m, d = civil_from_days(int_arg(args[0], "days->date"))
    Creme.a_to_list([SchemeInt.new(y), SchemeInt.new(m), SchemeInt.new(d)] of SchemeValue)
  end

  @[Creme::SchemeFn("leap-year?", min: 1, max: 1)]
  def leap_year_p(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeBool.of(leap?(int_arg(args[0], "leap-year?")))
  end

  @[Creme::SchemeFn("days-in-month", min: 2, max: 2)]
  def days_in_month(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    y = int_arg(args[0], "days-in-month")
    m = int_arg(args[1], "days-in-month")
    raise SchemeRuntimeError.new("days-in-month: no month #{m}") unless (1..12).includes?(m)
    SchemeInt.new(month_days(y, m))
  end

  @[Creme::SchemeFn("date-valid?", min: 3, max: 3)]
  def date_valid_p(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    return FALSE.as(SchemeValue) unless args.all?(SchemeInt)
    SchemeBool.of(valid_date?(int_arg(args[0], "date-valid?"), int_arg(args[1], "date-valid?"), int_arg(args[2], "date-valid?")))
  end

  # (weekday y m d) -> 1 for Monday .. 7 for Sunday (ISO 8601, as %u).
  @[Creme::SchemeFn("weekday", min: 3, max: 3)]
  def weekday(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    y, m, d = (0..2).map { |i| int_arg(args[i], "weekday") }
    SchemeInt.new((days_from_civil(y, m, d) + 3) % 7 + 1) # 1970-01-01 was a Thursday
  end

  # (iso-date->days text) -> "YYYY-MM-DD" or "YYYYMMDD" as days since 1970-01-01, #f when text is no such date;
  # (days->iso-date n) -> back.
  @[Creme::SchemeFn("iso-date->days", min: 1, max: 1)]
  def iso_date_to_days(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    text = args[0]
    return FALSE.as(SchemeValue) unless text.is_a?(SchemeStr)
    m = /\A([0-9]{4})-?([0-9]{2})-?([0-9]{2})\z/.match(text.value) || return FALSE.as(SchemeValue)
    y, mo, d = m[1].to_i64, m[2].to_i64, m[3].to_i64
    return FALSE.as(SchemeValue) unless (text.value.size == 8 || text.value.size == 10) && valid_date?(y, mo, d)
    SchemeInt.new(days_from_civil(y, mo, d))
  end

  @[Creme::SchemeFn("days->iso-date", min: 1, max: 1)]
  def days_to_iso_date(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    y, m, d = civil_from_days(int_arg(args[0], "days->iso-date"))
    year = y < 0 ? "-" + (-y).to_s.rjust(4, '0') : y.to_s.rjust(4, '0')
    SchemeStr.new("#{year}-#{m.to_s.rjust(2, '0')}-#{d.to_s.rjust(2, '0')}")
  end

  # -- helpers

  ISO_US = /\A([0-9]{4})-?([0-9]{2})-?([0-9]{2})(?:[T ]([0-9]{2})(?::?([0-9]{2})(?::?([0-9]{2})(?:[.,]([0-9]+))?)?)?)?\s*(Z|[+-][0-9]{2}(?::?[0-9]{2})?)?\z/i

  private def parse_iso_us(text : String, location : Time::Location) : Int64?
    m = ISO_US.match(text.strip) || return
    wall = iso_wall_us(m) || return
    zone = m[8]?
    return resolve_wall(wall, location) if zone.nil?
    return wall if zone.upcase == "Z"
    digits = zone[1..].delete(':')
    offset = digits[0, 2].to_i64 * 3600 + (digits.size > 2 ? digits[2, 2].to_i64 : 0_i64) * 60
    return if offset >= 86400
    zone.starts_with?('-') ? wall + offset * 1_000_000 : wall - offset * 1_000_000
  end

  private def iso_digits(value : SchemeValue, us : Int64) : Int64
    return value.value if value.is_a?(SchemeInt)
    return (us % 1_000_000 == 0 ? 0_i64 : 6_i64) if value.is_a?(SchemeSym) && value.name == "auto"
    -1_i64
  end

  # The date and time of an ISO_US match as microseconds since 1970 read as UTC, or nil for no such date or time.
  private def iso_wall_us(m : Regex::MatchData) : Int64?
    y, mo, d = m[1].to_i64, m[2].to_i64, m[3].to_i64
    return unless y >= 1 && valid_date?(y, mo, d)
    h, mi, s = {4, 5, 6}.map { |i| m[i]?.try(&.to_i64) || 0_i64 }
    frac = m[7]?.try { |fraction| (fraction + "000000")[0, 6].to_i64 } || 0_i64
    in_range = h == 24 ? mi == 0 && s == 0 && frac == 0 : h <= 23 && mi <= 59 && s <= 59
    return unless in_range
    (days_from_civil(y, mo, d) * 86400 + h * 3600 + mi * 60 + s) * 1_000_000 + frac
  end

  # A wall time (microseconds, as if UTC) in location -> its instant, as zoneinfo resolves it with fold=0.
  private def resolve_wall(wall : Int64, location : Time::Location) : Int64
    return wall if location == Time::Location::UTC
    day = 86400_i64 * 1_000_000
    before = offset_us(wall - day, location)
    after = offset_us(wall + day, location)
    first = wall - before
    return first if offset_us(first, location) == before
    second = wall - after
    return second if offset_us(second, location) == after
    first
  end

  private def offset_us(instant : Int64, location : Time::Location) : Int64
    location.lookup(time_of_us(instant.clamp(MIN_US, MAX_US), "")).offset.to_i64 * 1_000_000
  end

  private def us_of(t : Time) : Int64
    t.to_unix * 1_000_000 + t.nanosecond // 1000
  end

  # The instants Crystal's Time holds: 0001-01-01T00:00:00Z to 9999-12-31T23:59:59.999999Z.
  MIN_US = -62_135_596_800_000_000_i64
  MAX_US = 253_402_300_799_999_999_i64

  private def time_of_us(us : Int64, who : String) : Time
    raise SchemeRuntimeError.new("#{who}: time out of range (years 1 to 9999): #{us}") unless MIN_US <= us <= MAX_US
    Time.unix(us // 1_000_000) + Time::Span.new(nanoseconds: (us % 1_000_000) * 1000)
  end

  private def us_arg(v : SchemeValue, who : String) : Int64
    raise SchemeRuntimeError.new("#{who}: expected exact microseconds, got #{v.write_string}") unless v.is_a?(SchemeInt)
    v.value
  end

  private def zone_option(rest : Array(SchemeValue), who : String) : Time::Location
    opts = time_options(rest, who, %w[zone])
    opts["zone"]?.try { |zone| load_zone(zone, who) } || Time::Location::UTC
  end

  private def time_options(rest : Array(SchemeValue), who : String, known : Array(String)) : Hash(String, SchemeValue)
    raise SchemeRuntimeError.new("#{who}: options come in 'key value pairs") if rest.size.odd?
    opts = {} of String => SchemeValue
    rest.each_slice(2) do |(key, value)|
      unless key.is_a?(SchemeSym) && known.includes?(key.name)
        raise SchemeRuntimeError.new("#{who}: unknown option #{key.write_string} (#{known.map { |k| "'" + k }.join(", ")})")
      end
      opts[key.name] = value
    end
    opts
  end

  private def load_zone(z : SchemeValue | String, who : String) : Time::Location
    name = z.is_a?(SchemeStr) ? z.value : z.is_a?(String) ? z : raise SchemeRuntimeError.new("#{who}: expected a zone name, got #{z.as(SchemeValue).write_string}")
    load_zone?(name) || raise SchemeRuntimeError.new("#{who}: unknown time zone #{name}")
  end

  private def load_zone?(name : String) : Time::Location?
    return if name.empty? # Crystal reads "" as UTC
    return Time::Location.local if name == "local"
    return Time::Location::UTC if name == "UTC"
    Time::Location.load(name)
  rescue Time::Location::InvalidLocationNameError | File::NotFoundError | ArgumentError
    nil
  end

  private def leap?(y : Int64) : Bool
    y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)
  end

  private def month_days(y : Int64, m : Int64) : Int64
    case m
    when 1, 3, 5, 7, 8, 10, 12 then 31_i64
    when 4, 6, 9, 11           then 30_i64
    else                            leap?(y) ? 29_i64 : 28_i64
    end
  end

  private def valid_date?(y : Int64, m : Int64, d : Int64) : Bool
    (1..12).includes?(m) && d >= 1 && d <= month_days(y, m)
  end

  # Howard Hinnant's days_from_civil and civil_from_days.
  private def days_from_civil(y : Int64, m : Int64, d : Int64) : Int64
    y -= 1 if m <= 2
    era = y // 400
    yoe = y - era * 400
    doy = (153_i64 * (m > 2 ? m - 3 : m + 9) + 2) // 5 + d - 1
    doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
    era * 146097 + doe - 719468
  end

  private def civil_from_days(z : Int64) : {Int64, Int64, Int64}
    z += 719468
    era = z // 146097
    doe = z - era * 146097
    yoe = (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365
    y = yoe + era * 400
    doy = doe - (365_i64 * yoe + yoe // 4 - yoe // 100)
    mp = (5_i64 * doy + 2) // 153
    d = doy - (153_i64 * mp + 2) // 5 + 1
    m = mp < 10 ? mp + 3_i64 : mp - 9_i64
    {m <= 2 ? y + 1 : y, m, d}
  end

  # Epoch seconds -> a Time, to the nanosecond a float holds (it used to cut to milliseconds, so %6N printed zeros).
  private def time_from_epoch(v : SchemeValue, who : String) : Time
    epoch = Creme.as_f64(v, who)
    secs = epoch.floor
    Time.unix(secs.to_i64) + Time::Span.new(nanoseconds: ((epoch - secs) * 1e9).round.to_i64.clamp(0_i64, 999_999_999_i64))
  end
end

module Creme
  class Interpreter
    register_library ["creme", "builtin", "time"], Creme::Builtins::TimeLibrary
  end
end
