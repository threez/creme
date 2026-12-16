require "../../../spec_helper"
require "file_utils"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (creme file)) #{src}").write_string
end

private def run(src : String) : Creme::SchemeValue
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (creme file)) #{src}")
end

describe "file module" do
  it "writes, reads, checks existence, sizes, and deletes a file" do
    path = File.tempname("scheme_file_spec")
    begin
      w(%((file-write "#{path}" "hello"))).should eq("()")
      w(%((file-read "#{path}"))).should eq(%("hello"))
      w(%((file-exists? "#{path}"))).should eq("#t")
      w(%((file-size "#{path}"))).should eq("5")
      w(%((file-append "#{path}" " world"))).should eq("()")
      w(%((file-read "#{path}"))).should eq(%("hello world"))
    ensure
      File.delete(path) if File.exists?(path)
    end
  end

  it "reads lines" do
    path = File.tempname("scheme_file_spec_lines")
    File.write(path, "a\nb\nc\n")
    begin
      w(%((file-lines "#{path}"))).should eq(%(("a" "b" "c")))
    ensure
      File.delete(path)
    end
  end

  it "reports non-existence" do
    w(%((file-exists? "/no/such/path/scheme-spec"))).should eq("#f")
  end

  it "raises when reading a missing file" do
    expect_raises(Creme::SchemeRuntimeError, /file-read: file not found/) do
      run(%((file-read "/no/such/path/scheme-spec")))
    end
  end

  it "a missing-file error satisfies file-error?, catchable via guard" do
    w(%((guard (e ((file-error? e) 'is-file-error) (#t 'other)) (file-read "/no/such/path/scheme-spec")))).should eq("is-file-error")
  end

  it "opens a port for writing, closes it, then reads it back via an input port" do
    path = File.tempname("scheme_file_spec_ports")
    begin
      w(<<-SCM).should eq("#t")
        (let ((p (open-output-file "#{path}")))
          (write-string "line1" p)
          (write-char #\\newline p)
          (close-port p)
          (output-port? p))
        SCM
      w(<<-SCM).should eq(%("line1"))
        (let ((p (open-input-file "#{path}")))
          (let ((line (read-line p)))
            (close-port p)
            line))
        SCM
    ensure
      File.delete(path) if File.exists?(path)
    end
  end

  it "reports eof-object at end of an input port" do
    path = File.tempname("scheme_file_spec_eof")
    File.write(path, "")
    begin
      w(<<-SCM).should eq("#t")
        (let ((p (open-input-file "#{path}")))
          (let ((r (eof-object? (read-line p))))
            (close-port p)
            r))
        SCM
    ensure
      File.delete(path)
    end
  end

  it "call-with-output-file and call-with-input-file pass a port to the proc" do
    path = File.tempname("scheme_file_spec_call_with")
    begin
      w(%((call-with-output-file "#{path}" (lambda (p) (write-string "abc" p))))).should eq("()")
      w(%((call-with-input-file "#{path}" (lambda (p) (read-line p))))).should eq(%("abc"))
    ensure
      File.delete(path) if File.exists?(path)
    end
  end

  it "with-output-to-file and with-input-from-file redirect current ports" do
    path = File.tempname("scheme_file_spec_with")
    begin
      w(%((with-output-to-file "#{path}" (lambda () (display "redirected"))))).should eq("()")
      w(%((with-input-from-file "#{path}" (lambda () (read-line))))).should eq(%("redirected"))
    ensure
      File.delete(path) if File.exists?(path)
    end
  end
end

describe "directory-files" do
  it "lists a directory's names, sorted, without . and .." do
    dir = File.tempname("creme-dir-files")
    Dir.mkdir_p("#{dir}/sub")
    File.write("#{dir}/b.conf", "")
    File.write("#{dir}/a.conf", "")
    begin
      Creme.run_source(Creme::Interpreter.new(library_search_path: ["./modules"]), %((import (creme file)) (directory-files #{dir.inspect}))).write_string.should eq(%(("a.conf" "b.conf" "sub")))
      expect_raises(Creme::SchemeError, /directory-files/) do
        Creme.run_source(Creme::Interpreter.new(library_search_path: ["./modules"]), %((import (creme file)) (directory-files "#{dir}/missing")))
      end
    ensure
      FileUtils.rm_rf(dir)
    end
  end
end

describe "delete-directory and file-regular?" do
  it "removes an empty directory only, and tells a regular file from a directory" do
    dir = File.tempname("creme-dir-delete")
    Dir.mkdir_p("#{dir}/empty")
    Dir.mkdir_p("#{dir}/full")
    File.write("#{dir}/full/a.txt", "a")
    run = ->(src : String) { Creme.run_source(Creme::Interpreter.new(library_search_path: ["./modules"]), "(import (scheme base) (creme file)) #{src}").write_string }
    begin
      run.call(%((list (file-regular? "#{dir}/full/a.txt") (file-regular? "#{dir}/full") (file-regular? "#{dir}/none")))).should eq("(#t #f #f)")
      run.call(%((delete-directory "#{dir}/empty") (file-exists? "#{dir}/empty"))).should eq("#f")
      expect_raises(Creme::SchemeError, /delete-directory/) { run.call(%((delete-directory "#{dir}/full"))) }
      expect_raises(Creme::SchemeError, /delete-directory/) { run.call(%((delete-directory "#{dir}/missing"))) }
      File.exists?("#{dir}/full/a.txt").should be_true
    ensure
      FileUtils.rm_rf(dir)
    end
  end
end
