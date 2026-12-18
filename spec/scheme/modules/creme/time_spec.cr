require "../../../spec_helper"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme time)) #{src}").write_string
end

describe "time module" do
  it "formats and parses round-trip" do
    w(%((time->string (string->time "2026-07-10 12:30:00" "%Y-%m-%d %H:%M:%S") "%Y-%m-%d %H:%M:%S")))
      .should eq(%("2026-07-10 12:30:00"))
  end

  it "extracts date/time components" do
    epoch = "(string->time \"2026-07-10 12:30:45\" \"%Y-%m-%d %H:%M:%S\")"
    w("(time-year #{epoch})").should eq("2026")
    w("(time-month #{epoch})").should eq("7")
    w("(time-day #{epoch})").should eq("10")
    w("(time-hour #{epoch})").should eq("12")
    w("(time-minute #{epoch})").should eq("30")
    w("(time-second #{epoch})").should eq("45")
  end

  it "adds seconds and diffs" do
    w("(time-add 1000.0 5.0)").should eq("1005.0")
    w("(time-difference 1005.0 1000.0)").should eq("5.0")
  end

  it "current-time returns a plausible unix epoch float" do
    interp = Creme::Interpreter.new(library_search_path: ["./modules"])
    result = Creme.run_source(interp, "(import (creme time)) (current-time)")
    result.should be_a(Creme::SchemeFloat)
    result.as(Creme::SchemeFloat).value.should be > 1_700_000_000.0
  end
end

describe "string->time with one argument" do
  it "reads ISO 8601 timestamps the way Python's fromisoformat does" do
    interp = ->(src : String) { Creme.run_source(Creme::Interpreter.new(library_search_path: ["./modules"]), "(import (scheme base) (creme time)) #{src}").write_string }
    interp.call(%((string->time "2023-11-14T22:13:20Z"))).should eq("1700000000.0")
    interp.call(%((string->time "2023-11-14T23:13:20+01:00"))).should eq("1700000000.0")
    interp.call(%((string->time "2023-11-14T23:13+01:00"))).should eq("1699999980.0")
    interp.call(%((string->time "2023-11-14 22:13:20.5"))).should eq("1700000000.5")
    interp.call(%((string->time "2023-11-14T17:13:20-0500"))).should eq("1700000000.0")
    interp.call(%((string->time "2023-11-14"))).should eq("1699920000.0")
    expect_raises(Creme::SchemeError, /not an ISO 8601 time/) { interp.call(%((string->time "yesterday"))) }
  end
end

describe "time->string with a time zone" do
  it "formats in that zone, daylight saving included" do
    interp = ->(src : String) { Creme.run_source(Creme::Interpreter.new(library_search_path: ["./modules"]), "(import (scheme base) (creme time)) #{src}").write_string }
    interp.call(%((time->string 1700000000 "%F %R %:z" "Europe/Berlin"))).should eq(%("2023-11-14 23:13 +01:00"))
    interp.call(%((time->string 1690000000 "%F %R %:z" "Europe/Berlin"))).should eq(%("2023-07-22 06:26 +02:00"))
    interp.call(%((time->string 1700000000 "%u"))).should eq(%("2"))
    expect_raises(Creme::SchemeError, /unknown time zone/) { interp.call(%((time->string 1700000000 "%u" "Mars/Base"))) }
    interp.call(%((time->string 1700000000 "%:z" "local"))).should eq(%("#{Time.unix(1700000000).in(Time::Location.local).to_s("%:z")}"))
  end
end

describe "(creme time) exact instants and calendar dates" do
  it "reads ISO 8601 timestamps to exact microseconds" do
    w(%((iso->us "2026-12-17T08:05:00+01:00"))).should eq("1797491100000000")
    w(%((iso->us "2026-12-17 07:05Z"))).should eq("1797491100000000")
    w(%((iso->us "20261217T070500+0000"))).should eq("1797491100000000")
    w(%((iso->us "2026-01-01T00:00:00.1234567Z"))).should eq("1767225600123456")
    w(%((iso->us "2026-01-01T00:00:00,5Z"))).should eq("1767225600500000")
    w(%((iso->us "2026-12-16T24:00Z"))).should eq(w(%((iso->us "2026-12-17"))))
    w(%((string->time "2026-12-17T08:05+01"))).should eq("1797491100.0")
    w(%((list (iso->us "2026-12-17T08:05+01") (iso->us "2026-12-17T01:35-0530") (iso->us "2026-12-17T07:05:00 Z")))).should eq("(1797491100000000 1797491100000000 1797491100000000)")
    w(%((iso->us "1969-12-31T23:59:59.5Z"))).should eq("-500000")
    w(%((list (iso->us "2026-02-30") (iso->us "x") (iso->us "2026-12-17T25:00") (iso->us "2026-12-16T24:01")))).should eq("(#f #f #f #f)")
  end

  it "reads a time without offset as a wall time in a zone, as zoneinfo does with fold=0" do
    w(%((iso->us "2026-12-17T08:05" 'zone "Europe/Berlin"))).should eq("1797491100000000")
    w(%((iso->us "2026-07-01T12:00" 'zone "Europe/Berlin"))).should eq("1782900000000000")
    w(%((iso->us "2026-03-29T02:30" 'zone "Europe/Berlin"))).should eq("1774747800000000") # in the gap
    w(%((iso->us "2026-10-25T02:30" 'zone "Europe/Berlin"))).should eq("1792888200000000") # twice: the first
    w(%((local->us 2026 10 25 2 30 0 "Europe/Berlin"))).should eq("1792888200000000")
    w(%((iso->us "2026-12-17T07:05Z" 'zone "Europe/Berlin"))).should eq("1797491100000000") # an offset wins over zone
    expect_raises(Creme::SchemeError, /unknown time zone/) { w(%((iso->us "2026-12-17" 'zone "Mars/Olympus"))) }
  end

  it "writes instants in ISO 8601, in a zone, with 0, 3 or 6 fraction digits" do
    w(%((us->iso 1797491100000000))).should eq(%("2026-12-17T07:05:00Z"))
    w(%((us->iso 1797491100123456 'zone "Europe/Berlin" 'digits 3))).should eq(%("2026-12-17T08:05:00.123+01:00"))
    w(%((us->iso 1797491100123456 'digits 6))).should eq(%("2026-12-17T07:05:00.123456Z"))
    w(%((list (us->iso 1797491100123456 'digits 'auto) (us->iso 1797491100000000 'digits 'auto)))).should eq(%(("2026-12-17T07:05:00.123456Z" "2026-12-17T07:05:00Z")))
    w(%((us->iso 1774747800000000 'zone "Europe/Berlin"))).should eq(%("2026-03-29T03:30:00+02:00"))
    w(%((us->iso 1797491100000000 'zone "Europe/Berlin" 'minutes #t))).should eq(%("2026-12-17T08:05+01:00"))
    w(%((us->iso -500000 'digits 6))).should eq(%("1969-12-31T23:59:59.500000Z"))
    w(%((us->string 1797491100123456 "%H:%M:%S.%6N" "Europe/Berlin"))).should eq(%("08:05:00.123456"))
    w(%((list (time->us 1.5) (us->time 1500000)))).should eq("(1500000 1.5)")
    w(%((time->string 1.5 "%S.%6N"))).should eq(%("01.500000"))
    w(%((list (zone-valid? "Europe/Berlin") (zone-valid? "UTC") (zone-valid? "Mars/Olympus") (zone-valid? 3) (zone-valid? "")))).should eq("(#t #t #f #f #f)")
    w(%((iso->us "0001-01-01T00:30" 'zone "Europe/Berlin"))).should eq("-62135598208000000") # LMT, +0:53:28
    w(%((iso->us "0000-12-31"))).should eq("#f")
    expect_raises(Creme::SchemeError, /us->iso: time out of range/) { w(%((us->iso -99999999999999999))) }
    expect_raises(Creme::SchemeError, /us->iso: 'digits is 0, 3, 6 or 'auto/) { w(%((us->iso 0 'digits "x"))) }
    expect_raises(Creme::SchemeError, /time->us: out of range/) { w(%((time->us 1e300))) }
  end

  it "counts calendar dates in days since 1970" do
    w(%((list (date->days 2026 12 17) (days->date 20804) (days->date -1) (date->days 1970 1 1)))).should eq("(20804 (2026 12 17) (1969 12 31) 0)")
    w(%((list (weekday 2026 12 17) (weekday 1970 1 1) (weekday 2026 12 20)))).should eq("(4 4 7)")
    w(%((list (leap-year? 2000) (leap-year? 1900) (leap-year? 2024) (days-in-month 2024 2) (days-in-month 2026 2)))).should eq("(#t #f #t 29 28)")
    w(%((list (date-valid? 2024 2 29) (date-valid? 2026 2 29) (date-valid? 2026 13 1) (date-valid? 2026 1 0)))).should eq("(#t #f #f #f)")
    w(%((list (iso-date->days "2026-12-17") (iso-date->days "20261217") (iso-date->days "2026-1217") (iso-date->days "2026-02-30")))).should eq("(20804 20804 #f #f)")
    w(%((list (days->iso-date 20804) (days->iso-date -719528)))).should eq(%(("2026-12-17" "0000-01-01")))
    w(%((date->days 2026 2 30))).should eq(w(%((date->days 2026 3 2))))
  end

  it "now-iso, today, date-string, seconds-since and the seconds constants" do
    w(%((list (date-string 1797600123.0) (date-string 1797634800.0 'zone "Europe/Berlin") (string? (today)) (= (string-length (today 'zone "local")) 10)))).should eq(%(("2026-12-18" "2026-12-19" #t #t)))
    w(%((list (string-length (now-iso 'zone "UTC")) (char=? (string-ref (now-iso 'zone "UTC") (- (string-length (now-iso 'zone "UTC")) 1)) #\\Z) (seconds-since (- (current-time) 100)) seconds-per-day))).should match(/\A\(\d+ #t 100 86400\)\z/)
  end
end
