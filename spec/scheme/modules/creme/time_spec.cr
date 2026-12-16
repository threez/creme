require "../../../spec_helper"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (creme time)) #{src}").write_string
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
    interp = ->(src : String) { Creme.run_source(Creme::Interpreter.new(library_search_path: ["./modules"]), "(import (creme time)) #{src}").write_string }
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
    interp = ->(src : String) { Creme.run_source(Creme::Interpreter.new(library_search_path: ["./modules"]), "(import (creme time)) #{src}").write_string }
    interp.call(%((time->string 1700000000 "%F %R %:z" "Europe/Berlin"))).should eq(%("2023-11-14 23:13 +01:00"))
    interp.call(%((time->string 1690000000 "%F %R %:z" "Europe/Berlin"))).should eq(%("2023-07-22 06:26 +02:00"))
    interp.call(%((time->string 1700000000 "%u"))).should eq(%("2"))
    expect_raises(Creme::SchemeError, /unknown time zone/) { interp.call(%((time->string 1700000000 "%u" "Mars/Base"))) }
    interp.call(%((time->string 1700000000 "%:z" "local"))).should eq(%("#{Time.unix(1700000000).in(Time::Location.local).to_s("%:z")}"))
  end
end
