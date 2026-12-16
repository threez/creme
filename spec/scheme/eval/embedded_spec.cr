require "../../spec_helper"
require "file_utils"

# Bundled libraries are embedded in the binary (src/creme/library/,
# eval/embedded.cr): an interpreter with no library_search_path still imports
# them, the way an embedding host's binary has to without creme's modules/.
private def bare : Creme::Interpreter
  Creme::Interpreter.new(library_search_path: [] of String)
end

# Adds embedded files for one example and removes them again.
private def with_embedded(files : Hash(String, String), &)
  files.each { |path, source| Creme::Embedded.add(path, source) }
  begin
    yield
  ensure
    files.each_key { |path| Creme::Embedded::SOURCES.delete(path) }
  end
end

describe Creme::Embedded do
  it "imports R7RS and bundled libraries with no search path" do
    Creme.run_source(bare, %((import (scheme base) (scheme char) (creme string)) (string-upcase "hi"))).as(Creme::SchemeStr).value.should eq("HI")
  end

  it "imports a library built on others, all from the embedded sources" do
    html = Creme.run_source(bare, %((import (scheme base) (creme html)) (html->string '(p "a < b"))))
    html.as(Creme::SchemeStr).value.should eq("<p>a &lt; b</p>")
  end

  it "reads an included file from the embedded sources too" do
    with_embedded({
      "embed-spec/inc.sld"      => %((define-library (embed-spec inc) (import (scheme base)) (export answer) (include "inc/body.scm"))),
      "embed-spec/inc/body.scm" => "(define answer (* 6 7))",
    }) do
      Creme.run_source(bare, "(import (embed-spec inc)) answer").as(Creme::SchemeInt).value.should eq(42_i64)
    end
  end

  it "prefers a library on the search path over the embedded copy" do
    dir = File.join(Dir.tempdir, "creme-embedded-spec-#{Random.new.hex(4)}")
    FileUtils.mkdir_p(File.join(dir, "creme"))
    File.write(File.join(dir, "creme", "json.sld"), %((define-library (creme json) (import (scheme base)) (export json-read) (begin (define (json-read . _) "from disk")))))
    begin
      interp = Creme::Interpreter.new(library_search_path: [dir])
      Creme.run_source(interp, "(import (creme json)) (json-read)").as(Creme::SchemeStr).value.should eq("from disk")
    ensure
      FileUtils.rm_rf(dir)
    end
  end

  it "lists embedded libraries in available_libraries" do
    bare.available_libraries.should contain("creme json")
    bare.available_libraries.should contain("scheme base")
  end

  it "says which require is missing for a bundled library that is not compiled in" do
    source = Creme::Embedded::SOURCES.delete("creme/abbrev.sld") || raise "creme/abbrev.sld is not embedded"
    begin
      expect_raises(Creme::SchemeRuntimeError, %r{unknown library \(creme abbrev\): it is bundled with creme but not compiled into this program; add `require "creme/library/abbrev"`}) do
        Creme.run_source(bare, "(import (creme abbrev))")
      end
    ensure
      Creme::Embedded.add("creme/abbrev.sld", source)
    end
  end

  it "keeps the plain error for a library creme does not bundle" do
    expect_raises(Creme::SchemeRuntimeError, /unknown library \(no such\)$/) do
      Creme.run_source(bare, "(import (no such))")
    end
  end

  it "lets a sandbox import an allowed bundled library without a search path" do
    interp = Creme::Interpreter.sandboxed(allowed_libraries: ["scheme base", "creme json"])
    interp.library_search_path.should be_empty
    result = Creme.run_source(interp, %((import (scheme base) (creme json)) (json-read "[1, 2]")))
    Creme.from_scheme(result).should eq([1_i64, 2_i64])
  end
end
