require "../../../spec_helper"

# html-unescape's answers are those of Python's html.unescape (3.15), which reads references as HTML5 does.
private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme html) (creme html-entities)) #{src}").write_string
end

describe "(creme html-entities) and html-unescape" do
  it "unescapes named references, with and without their ;" do
    w(<<-SCM).should eq("\"a & b <p> © 2026 Ärger\"")
      (html-unescape "a &amp; b &lt;p&gt; &copy 2026 &Auml;rger")
      SCM
  end

  it "unescapes the longest known name at the start of an unknown one" do
    w(<<-SCM).should eq("\"¬it; ∉ &x Æx;\"")
      (html-unescape "&notit; &notin; &ampx &AEligx;")
      SCM
  end

  it "unescapes decimal and hexadecimal references" do
    w(<<-SCM).should eq("\"ABC € 😀\"")
      (html-unescape "&#65;&#x42;&#X43 &#8364; &#x1F600;")
      SCM
  end

  it "unescapes the code points HTML5 replaces or drops" do
    w(<<-SCM).should eq("\"[–] [€] [�] [\\r] [] [] []\"")
      (html-unescape "[&#150;] [&#128;] [&#0;] [&#13;] [&#1;] [&#xFFFF;] [&#x10FFFE;]")
      SCM
  end

  it "unescapes surrogates and numbers past U+10FFFF" do
    w(<<-SCM).should eq("\"[�] [�] [�]\"")
      (html-unescape "[&#xD800;] [&#1114112;] [&#99999999999999999999;]")
      SCM
  end

  it "unescapes what is not a reference" do
    w(<<-SCM).should eq("\"& x &; &#; &#x; &unknown; AT&T\"")
      (html-unescape "& x &; &#; &#x; &unknown; AT&T")
      SCM
  end

  it "unescapes multi-character references" do
    w(<<-SCM).should eq("\"≂̸ fj   \"")
      (html-unescape "&NotEqualTilde; &fjlig; &ThickSpace;")
      SCM
  end

  it "leaves text without references as it is" do
    w(%((let ((s "no references here")) (eq? s (html-unescape s))))).should eq("#t")
  end

  it "knows the table: names, the replaced and the dropped code points" do
    w(<<-SCM).should eq(%(("&" "&" #f "–" #f #t #f)))
      (list (html-entity "amp;") (html-entity "amp") (html-entity "ampx") (html-charref-replacement 150)
            (html-charref-replacement 65) (html-charref-dropped? 1) (html-charref-dropped? 65))
      SCM
  end
end
