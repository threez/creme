require "../../../spec_helper"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme data) (creme command)) #{src}").write_string
end

describe "(creme command)" do
  it "runs a command and gives its exit code and output" do
    w(%((command-run "sh" '("-c" "echo out; echo err >&2; exit 3")))).should eq(%(((exit . 3) (stdout . "out\\n") (stderr . "err\\n") (timed-out . #f))))
    w(%((command-ok? (command-run "true" '())))).should eq("#t")
    w(%((command-ok? (command-run "false" '())))).should eq("#f")
  end

  it "passes environment and working directory" do
    w(%((ref (command-run "sh" '("-c" "printf %s $CREME_X") 'env '(("CREME_X" . "hi"))) 'stdout))).should eq(%("hi"))
    w(%((ref (command-run "pwd" '() 'chdir "/") 'stdout))).should eq(%("/\\n"))
  end

  it "removes a variable whose value is #f" do
    ENV["CREME_UNSET_ME"] = "set"
    begin
      w(%((ref (command-run "sh" '("-c" "printf %s ${CREME_UNSET_ME:-gone}") 'env '(("CREME_UNSET_ME" . #f))) 'stdout))).should eq(%("gone"))
      w(%((ref (command-run "sh" '("-c" "printf %s ${CREME_UNSET_ME:-gone}")) 'stdout))).should eq(%("set"))
    ensure
      ENV.delete("CREME_UNSET_ME")
    end
  end

  it "stops a command that runs too long" do
    started = Time.instant
    w(%((let ((r (command-run "sleep" '("5") 'timeout 0.3))) (list (ref r 'timed-out) (< (ref r 'exit) 0))))).should eq("(#t #t)")
    (Time.instant - started).should be < 3.seconds
  end

  it "runs several at once and keeps their order" do
    started = Time.instant
    w(%((map (lambda (r) (ref r 'stdout)) (command-run-all (list (list "sh" '("-c" "sleep 1; echo a")) (list "sh" '("-c" "sleep 1; echo b")) (list "echo" '("c"))))))).should eq(%(("a\\n" "b\\n" "c\\n")))
    (Time.instant - started).should be < 1.8.seconds
  end

  it "reads JSON output as data, #f when it is not JSON" do
    w(%((command-data (command-run "echo" '("{\\"n\\": [1, 2]}"))))).should eq("((n 1 2))")
    w(%((command-data (command-run "echo" '("not json"))))).should eq("#f")
    w(%((eq? (cdr (assq 'e (command-data (command-run "echo" '("{\\"e\\": {}}")) 'exact))) json-empty-object))).should eq("#t")
  end

  it "raises when the program does not exist" do
    expect_raises(Creme::SchemeError, /process-spawn/) { w(%((command-run "/nonexistent/creme-x" '()))) }
  end
end
