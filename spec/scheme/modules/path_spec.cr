require "../../spec_helper"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (creme path) (creme format) (scheme base)) #{src}").write_string
end

describe "path module" do
  it "builds an absolute path from quoted symbol segments" do
    w(%((path 'todos 'complete))).should eq(%("/todos/complete"))
  end

  it "folds literal segments around a dynamic one, same as hand-written string-append" do
    w(<<-SCHEME).should eq(%("/todos/42/complete"))
      (define id 42)
      (path 'todos id 'complete)
      SCHEME
  end

  it "stringifies a dynamic segment via symbol->string/number->string as appropriate" do
    w(<<-SCHEME).should eq(%("/a/1/b"))
      (define x 1)
      (path 'a x 'b)
      SCHEME
  end

  it "accepts string and number literal segments too" do
    w(%((path "todos" 3 'complete))).should eq(%("/todos/3/complete"))
  end

  it "returns \"/\" for zero segments" do
    w(%((path))).should eq(%("/"))
  end

  it "builds a relative path with no leading slash" do
    w(<<-SCHEME).should eq(%("todos/42"))
      (define id 42)
      (rel-path 'todos id)
      SCHEME
  end

  it "returns \"\" for zero segments in rel-path" do
    w(%((rel-path))).should eq(%(""))
  end

  it "escapes a literal ~ in a static segment so it isn't misread as a format directive" do
    w(<<-SCHEME).should eq(%("/a~b/1"))
      (define id 1)
      (path "a~b" id)
      SCHEME
  end

  it "handles multiple dynamic segments in one path" do
    w(<<-SCHEME).should eq(%("/a/1/b/2"))
      (define id 1)
      (path 'a id 'b (* id 2))
      SCHEME
  end
end

private def wp(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (creme path)) #{src}").write_string
end

describe "(creme path) expand-user" do
  it "replaces a leading ~ with HOME and leaves the rest" do
    home = ENV["HOME"]
    wp(%((list (expand-user "~") (expand-user "~/x/y") (expand-user "~bob/x") (expand-user "/a/~")))).should eq(%(("#{home}" "#{home}/x/y" "~bob/x" "/a/~")))
  end

  it "basename gives the last part; trailing and repeated slashes do not count" do
    w(%((list (basename "a/b/c.txt") (basename "c") (basename "a/b/") (basename "//a//b//") (basename "") (basename "/")))).should eq(%(("c.txt" "c" "b" "b" "" "")))
  end

  it "absolute-path resolves against the current directory, dropping . and resolving .." do
    cwd = Dir.current
    w(%((list (absolute-path "/a/./b//c/../d") (absolute-path "x/../y") (absolute-path "/../a")))).should eq(%(("/a/b/d" "#{cwd}/y" "/a")))
  end

  it "which finds a program on PATH, or gives #f" do
    w(%((which "sh"))).should match(/\A"\/.*sh"\z/)
    w(%((which "no-such-program-xyz"))).should eq("#f")
  end

  it "path-clean drops repeated slashes, . parts and a trailing slash" do
    w(%((list (path-clean "a//b/./c/") (path-clean "/a//b/") (path-clean "") (path-clean "./") (path-clean "/")))).should eq(%(("a/b/c" "/a/b" "." "." "/")))
  end

  it "path-parent is the directory part" do
    w(%((list (path-parent "a/b/c") (path-parent "c") (path-parent "/c") (path-parent "/") (path-parent "")))).should eq(%(("a/b" "." "/" "/" ".")))
  end
end
