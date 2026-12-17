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

private def wc(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme data) (creme command) (creme file) (creme tempfile)) #{src}").write_string
end

describe "(creme command) stdin, output files, byte caps and checks" do
  it "feeds 'input to stdin, as a string or a bytevector" do
    wc(%((ref (command-run "cat" '() 'input "héllo\nworld") 'stdout))).should eq(%("héllo\\nworld"))
    wc(%((ref (command-run "wc" '("-c") 'input (bytevector 1 2 3 4)) 'stdout))).should match(/^"\s*4\\n"$/)
    wc(%((ref (command-run "cat" '()) 'stdout))).should eq(%(""))
  end

  it "writes stdout to the 'output file instead of the result" do
    wc(<<-SCM).should eq(%(("" "abc")))
      (call-with-temp-directory "cmd"
        (lambda (d)
          (let* ((p (string-append d "/out.txt")) (r (command-run "printf" '("abc") 'output p)))
            (list (ref r 'stdout) (file-read p)))))
      SCM
  end

  it "stops a command whose stdout passes 'max-bytes" do
    wc(<<-SCM).should eq(%((#t #f "" #f)))
      (let ((r (command-run "yes" '() 'max-bytes 10000 'timeout 20)))
        (list (ref r 'too-large) (ref r 'timed-out) (ref r 'stdout) (command-ok? r)))
      SCM
    wc(<<-SCM).should eq(%((#f "abc" #t)))
      (let ((r (command-run "printf" '("abc") 'max-bytes 10)))
        (list (ref r 'too-large) (ref r 'stdout) (command-ok? r)))
      SCM
  end

  it "raises a command failure with 'check, with the end of stderr" do
    wc(<<-SCM).should eq(%(("sh: exit 3: bad thing" 3)))
      (guard (e ((command-failure? e) (list (error-object-message e) (ref (command-failure-result e) 'exit))))
        (command-run "sh" '("-c" "echo out; echo bad thing >&2; exit 3") 'check #t))
      SCM
    wc(<<-SCM).should eq(%("sh: exit 1: only stdout"))
      (guard (e ((command-failure? e) (error-object-message e)))
        (command-run "sh" '("-c" "echo only stdout; exit 1") 'check #t))
      SCM
    wc(<<-SCM).should eq(%("sleep: timed out"))
      (guard (e ((command-failure? e) (error-object-message e)))
        (command-run "sleep" '("5") 'timeout 0.3 'check #t))
      SCM
    wc(%((ref (command-run "true" '() 'check #t) 'exit))).should eq("0")
  end

  it "checks every command of command-run-all only once all have ended" do
    wc(<<-SCM).should eq(%("false: exit 1"))
      (guard (e ((command-failure? e) (error-object-message e)))
        (command-run-all (list (list "false" '() 'check #t)
                               (list "sh" '("-c" "sleep 0.2; echo done") 'check #t))))
      SCM
  end
end
