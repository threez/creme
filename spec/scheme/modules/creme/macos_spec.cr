require "../../../spec_helper"
require "file_utils"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme macos)) #{src}").write_string
end

# A stand-in osascript first on PATH: it records its script argument and answers as the case says.
private def with_osascript(body : String, &)
  dir = File.join(Dir.tempdir, "creme-osa-#{Process.pid}-#{Random.rand(1_000_000)}")
  Dir.mkdir_p(dir)
  File.write(File.join(dir, "osascript"), "#!/bin/sh\nprintf '%s' \"$2\" > \"$OSA_SEEN\"\n#{body}\n")
  File.chmod(File.join(dir, "osascript"), 0o755)
  seen = File.join(dir, "seen")
  old = {ENV["PATH"], ENV["OSA_SEEN"]?}
  ENV["PATH"] = "#{dir}:#{old[0]}"
  ENV["OSA_SEEN"] = seen
  begin
    yield seen
  ensure
    ENV["PATH"] = old[0]
    if was = old[1]
      ENV["OSA_SEEN"] = was
    else
      ENV.delete("OSA_SEEN")
    end
    FileUtils.rm_rf(dir)
  end
end

describe "(creme macos)" do
  it "quotes text as an AppleScript string" do
    w(%((osa-quote "a \\"b\\" \\\\ c"))).should eq(%("\\"a \\\\\\"b\\\\\\" \\\\\\\\ c\\""))
  end

  it "shows a dialog and returns the button and the text" do
    with_osascript(%(echo "button returned:Close, text returned:fine, with comma")) do |seen|
      w(%((osa-dialog "Hi \\"you\\"" 'title "T" 'buttons '("Skip" "Close") 'default "Close" 'input "" 'icon 'note))).should eq(%(("Close" . "fine, with comma")))
      File.read(seen).should eq(%(display dialog "Hi \\"you\\"" with title "T" default answer "" buttons {"Skip", "Close"} default button "Close" with icon note))
    end
  end

  it "gives an empty text without an input field" do
    with_osascript(%(echo "button returned:OK")) do |seen|
      w(%((osa-dialog "Sure?"))).should eq(%(("OK" . "")))
      File.read(seen).should eq(%(display dialog "Sure?"))
    end
  end

  it "returns #f when the person cancels, and raises on other failures" do
    with_osascript(%(echo "execution error: User canceled. (-128)" >&2; exit 1)) { w(%((osa-dialog "x"))).should eq("#f") }
    with_osascript(%(echo "syntax error: nope" >&2; exit 1)) do
      expect_raises(Exception, /osascript: syntax error: nope/) { w(%((osa-dialog "x"))) }
    end
  end

  it "posts a notification" do
    with_osascript(%(exit 0)) do |seen|
      w(%((osa-notify "Done" 'title "Job" 'subtitle "s" 'sound "Ping"))).should eq("#t")
      File.read(seen).should eq(%(display notification "Done" with title "Job" subtitle "s" sound name "Ping"))
    end
  end

  it "runs a script and gives what it printed" do
    with_osascript(%(echo 42)) { w(%((osa-run "1+41"))).should eq(%("42")) }
    with_osascript(%(echo bad >&2; exit 1)) do
      expect_raises(Exception, /osascript: bad/) { w(%((osa-run "x"))) }
    end
  end
end
