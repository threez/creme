require "../../../spec_helper"

private def cli_interp : Creme::Interpreter
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, <<-SCM)
    (import (scheme base) (scheme write) (creme cli))
    (define spec
      (make-cli "demo" "A demo tool"
        (list (flag "days" "--days" "How many days back to look, a long help text that must wrap onto a second line here" 'integer 3)
              (flag "doc" "--doc" "A document" 'string 'repeat #t)
              (flag "state" "--state" "The state" 'string 'required #t 'choices '("open" "done"))
              (flag "dry-run" '("-n" "--dry-run") "Do nothing")
              (positional "action" "What to do" 'choices '("find" "mark"))
              (positional "ids" "The ids" 'nargs '*))))
    (define (try args)
      (guard (e ((cli-error? e) (list 'error (cli-error-message e))))
        (parse-cli spec args)))
    (define err (open-output-string))
    SCM
  interp
end

private def cw(interp : Creme::Interpreter, src : String) : String
  Creme.run_source(interp, src).write_string
end

describe "(creme cli) repeat, required, choices, nargs, --, usage errors" do
  it "parses repeatable, required and choice flags, rest positionals and --" do
    i = cli_interp
    cw(i, %((try '("find" "--state" "open")))).should eq(%((("days" . 3) ("doc") ("state" . "open") ("dry-run" . #f) ("action" . "find") ("ids"))))
    cw(i, %((try '("mark" "--state=done" "--doc" "a" "--doc=b" "-n" "1" "2" "--" "--x"))))
      .should eq(%((("days" . 3) ("doc" "a" "b") ("state" . "done") ("dry-run" . #t) ("action" . "mark") ("ids" "1" "2" "--x"))))
  end

  it "reports usage errors as cli-error conditions" do
    i = cli_interp
    {
      %(("find"))                                 => "missing required option --state",
      %(("zap" "--state" "open"))                 => "action: zap is not one of find, mark",
      %(("find" "--state" "nope"))                => "--state: nope is not one of open, done (did you mean open?)",
      %(("find" "--state" "open" "--days" "x"))   => "--days: expected an integer, got x",
      %(("find" "--state" "open" "--days" "1.5")) => "--days: expected an integer, got 1.5",
      %(("find" "--state" "open" "--dry-run=1"))  => "--dry-run: takes no value",
      %(("find" "--state" "open" "--bogus"))      => "unknown option --bogus",
      %(("find" "--state" "open" "--dry"))        => "unknown option --dry (did you mean --dry-run?)",
      %(("find" "--state"))                       => "--state: missing value",
      %(("--state" "open"))                       => "missing required argument <action>",
    }.each do |args, message|
      cw(i, %((try '#{args}))).should eq(%((error "#{message}")))
    end
  end

  it "writes help with metavars, notes and wrapped text" do
    Creme.run_source(cli_interp, %((cli-usage spec))).as(Creme::SchemeStr).value.should eq(<<-TXT)
      demo - A demo tool

      Usage: demo [options] <action> [<ids>...]

      Arguments:
        action                What to do (one of: find, mark)
        ids                   The ids (optional)

      Options:
        --days DAYS           How many days back to look, a long help text that must
                              wrap onto a second line here (default: 3)
        --doc DOC             A document (repeatable)
        --state {open,done}   The state (required)
        -n, --dry-run         Do nothing
        -h, --help            Show this help message

      TXT
  end

  it "parse-cli-or-exit and cli-fail print the usage line and PROG: error: on stderr and exit 2" do
    i = cli_interp
    ex = expect_raises(Creme::SchemeExit) do
      Creme.run_source(i, %((parameterize ((current-error-port err)) (parse-cli-or-exit spec '("find" "--bogus")))))
    end
    ex.code.should eq(2)
    Creme.run_source(i, "(get-output-string err)").as(Creme::SchemeStr).value
      .should eq("Usage: demo [options] <action> [<ids>...]\ndemo: error: unknown option --bogus\n")
    i2 = cli_interp
    ex = expect_raises(Creme::SchemeExit) do
      Creme.run_source(i2, %((parameterize ((current-error-port err)) (cli-fail spec "--days and --doc conflict"))))
    end
    ex.code.should eq(2)
    Creme.run_source(i2, "(get-output-string err)").as(Creme::SchemeStr).value
      .should eq("Usage: demo [options] <action> [<ids>...]\ndemo: error: --days and --doc conflict\n")
  end

  it "keeps the command forms, and names the command in its usage errors" do
    i = Creme::Interpreter.new(library_search_path: ["./modules"])
    Creme.run_source(i, <<-SCM)
      (import (scheme base) (creme cli))
      (define spec
        (make-cli "tool" "my tool"
          (list (command 'build "build" "Build it"
                         (flag "release" "--release" "optimized")
                         (positional "target" "what to build"))
                (command 'clean '("clean" "rm") "Remove build output"))))
      (define err (open-output-string))
      SCM
    cw(i, %((parse-cli spec '("build" "--release" "x")))).should eq(%((("*command*" . build) ("release" . #t) ("target" . "x"))))
    cw(i, %((cli-command (parse-cli spec '("rm"))))).should eq("clean")
    cw(i, %((parse-cli spec '("nope" "--x")))).should eq(%((("*command*" . #f))))
    expect_raises(Creme::SchemeExit) do
      Creme.run_source(i, %((parameterize ((current-error-port err)) (parse-cli-or-exit spec '("build" "--release")))))
    end
    Creme.run_source(i, "(get-output-string err)").as(Creme::SchemeStr).value
      .should eq("Usage: tool build [options] <target>\ntool build: error: missing required argument <target>\n")
  end

  it "prints the commands for a leading --help, and requires a command where asked" do
    i = Creme::Interpreter.new(library_search_path: ["./modules"])
    Creme.run_source(i, <<-SCM)
      (import (scheme base) (creme cli))
      (define spec
        (make-cli "tool" "my tool"
          (list (command 'build "build" "Build it")
                (command 'clean '("clean" "rm") "Remove build output"))))
      (define err (open-output-string))
      (define out (open-output-string))
      SCM
    ex = expect_raises(Creme::SchemeExit) do
      Creme.run_source(i, %((parameterize ((current-output-port out)) (parse-cli spec '("--help")))))
    end
    ex.code.should eq(0)
    Creme.run_source(i, "(get-output-string out)").as(Creme::SchemeStr).value.should contain("Commands:\n")
    cw(i, %((cli-command (parse-command-or-exit spec '("rm"))))).should eq("clean")
    ["'()", "'(\"nope\")", "'(\"--bogus\")"].each do |args|
      ex = expect_raises(Creme::SchemeExit) do
        Creme.run_source(i, %((parameterize ((current-error-port err)) (parse-command-or-exit spec #{args}))))
      end
      ex.code.should eq(2)
    end
    Creme.run_source(i, "(get-output-string err)").as(Creme::SchemeStr).value
      .should eq("Usage: tool <command> [options]\ntool: error: a command is required (build, clean)\n" \
                 "Usage: tool <command> [options]\ntool: error: unknown command nope (build, clean)\n" \
                 "Usage: tool <command> [options]\ntool: error: unknown option --bogus\n")
  end

  it "keeps the old flag and positional forms" do
    i = Creme::Interpreter.new(library_search_path: ["./modules"])
    cw(i, <<-SCM).should eq(%((("html" . #f) ("step" . 200) ("ratio" . 1.5) ("in" . "a") ("out" . #f))))
      (import (scheme base) (creme cli))
      (parse-cli (make-cli "p" "d" (list (flag "html" "--html" "h")
                                         (flag "step" "--step" "s" 'integer 200)
                                         (flag "ratio" "--ratio" "r" 'float)
                                         (positional "in" "input")
                                         (positional "out" "output" #f)))
                 '("--ratio" "1.5" "a"))
      SCM
  end

  it "types positionals, suggests a choice, and reads a negative number as an argument" do
    i = Creme::Interpreter.new(library_search_path: ["./modules"])
    Creme.run_source(i, <<-SCM)
      (import (scheme base) (creme cli))
      (define spec
        (make-cli "t" "typed"
          (list (flag "mode" "--mode" "how" 'string "fast" 'choices '("fast" "slow"))
                (positional "id" "an id" 'type 'integer)
                (positional "ratio" "a ratio" #f 'type 'float))))
      (define (try args) (guard (e ((cli-error? e) (cli-error-message e))) (parse-cli spec args)))
      SCM
    cw(i, %((list (try '("12" "0.5")) (try '("-3")) (try '("x")) (try '("1" "--mode" "slwo"))))).should eq(%(((("mode" . "fast") ("id" . 12) ("ratio" . 0.5)) (("mode" . "fast") ("id" . -3) ("ratio" . #f)) "id: expected an integer, got x" "--mode: slwo is not one of fast, slow (did you mean slow?)")))
  end

  it "reads global flags before the command, and lists them in the help" do
    i = Creme::Interpreter.new(library_search_path: ["./modules"])
    Creme.run_source(i, <<-SCM)
      (import (scheme base) (creme cli))
      (define spec
        (make-cli "tool" "my tool"
          (list (flag "config" "--config" "the config file" 'string "")
                (flag "verbose" "-v" "say more")
                (command 'build "build" "Build it" (flag "release" "--release" "optimized")))))
      SCM
    cw(i, %((parse-cli spec '("--config" "build" "-v" "build" "--release")))).should eq(
      %((("*command*" . build) ("release" . #t) ("config" . "build") ("verbose" . #t))))
    cw(i, %((parse-cli spec '("build")))).should eq(%((("*command*" . build) ("release" . #f) ("config" . "") ("verbose" . #f))))
    cw(i, %((cli-usage spec))).should contain(%(Options (before the command):\\n  --config))
  end

  it "reads decimal numbers only, refuses an option as a value, and names an unknown leading option" do
    i = Creme::Interpreter.new(library_search_path: ["./modules"])
    Creme.run_source(i, <<-SCM)
      (import (scheme base) (creme cli))
      (define spec
        (make-cli "t" "typed"
          (list (flag "n" "--n" "a count" 'integer 0)
                (flag "text" "--text" "a text" 'string "")
                (positional "kind" "a kind" #f 'choices '("alpha" "beta")))))
      (define (try args) (guard (e ((cli-error? e) (cli-error-message e))) (cli-get (parse-cli spec args) "n")))
      (define tool
        (make-cli "tool" "my tool"
          (list (flag "config" "--config" "the config file" 'string "")
                (command 'build "build" "Build it"))))
      SCM
    {
      %(("--n" "+7"))    => "7",
      %(("--n" "-3"))    => "-3",
      %(("--n" "#x7"))   => %("--n: expected an integer, got #x7"),
      %(("--n" "14/2"))  => %("--n: expected an integer, got 14/2"),
      %(("--n" "1_0"))   => %("--n: expected an integer, got 1_0"),
      %(("--n" " 7"))    => %("--n: expected an integer, got  7"),
      %(("--text" "-x")) => %("--text: missing value"),
      %(("--text=-x"))   => "0",
      %(("alpah"))       => %("kind: alpah is not one of alpha, beta (did you mean alpha?)"),
    }.each do |args, want|
      cw(i, "(try '#{args})").should eq(want)
    end
    cw(i, %((guard (e ((cli-error? e) (cli-error-message e))) (parse-cli spec '("--help=x"))))).should eq(%("--help: takes no value"))
  end
end
