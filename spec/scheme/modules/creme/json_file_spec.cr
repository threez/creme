require "../../../spec_helper"
require "file_utils"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme data) (creme json-file)) #{src}").write_string
end

describe "(creme json-file)" do
  it "writes data atomically, making the directories, and reads it back" do
    dir = File.join(Dir.tempdir, "creme-json-file-#{Random.rand(1_000_000)}")
    path = File.join(dir, "a", "state.json")
    begin
      w(%((json-file-write! "#{path}" '((fails . 2) (seen "x")))))
      File.exists?("#{path}.tmp").should be_false
      JSON.parse(File.read(path)).should eq(JSON.parse(%({"fails": 2, "seen": ["x"]})))
      w(%((ref (json-file-read "#{path}") 'seen 0))).should eq(%("x"))
    ensure
      FileUtils.rm_rf(dir)
    end
  end

  it "gives the default for a missing file or one that is not JSON" do
    path = File.join(Dir.tempdir, "creme-json-file-#{Random.rand(1_000_000)}.json")
    w(%((json-file-read "#{path}"))).should eq("#f")
    w(%((json-file-read "#{path}" '()))).should eq("()")
    File.write(path, "{not json")
    begin
      w(%((json-file-read "#{path}" 'broken))).should eq("broken")
    ensure
      File.delete(path)
    end
  end
end

private def wj(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme data) (creme json-file) (creme file) (creme tempfile)) #{src}").write_string
end

describe "(creme json-file) exact reading and compact writing" do
  it "keeps null, {} and [] apart with 'exact, and writes one line with 'compact" do
    wj(<<-SCM).should eq(%((#f #f "{\\"a\\":null,\\"b\\":{},\\"c\\":[]}\\n" dflt)))
      (call-with-temp-directory "jf"
        (lambda (d)
          (let ((p (string-append d "/s.json")))
            (file-write p "{\\"a\\": null, \\"b\\": {}, \\"c\\": []}")
            (let ((plain (json-file-read p)) (exact (json-file-read p 'exact)))
              (json-file-write! p exact 'compact)
              (list (ref plain 'a) (eq? (ref exact 'a) (ref exact 'b)) (file-read p)
                    (json-file-read (string-append d "/none") 'exact 'dflt))))))
      SCM
  end
end

describe "(creme json-file) with a bare file name" do
  it "writes into the working directory" do
    name = "creme-json-file-#{Random.rand(1_000_000)}.json"
    begin
      w(%((json-file-write! "#{name}" '((a . 1))) (ref (json-file-read "#{name}") 'a))).should eq("1")
    ensure
      File.delete(name) if File.exists?(name)
    end
  end
end
