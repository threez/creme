require "../../../spec_helper"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme mail)) #{src}").write_string
end

# The answers of Python's email.utils.parseaddr / getaddresses (3.9 and 3.15 agree).
CREME_MAIL_CASES = [
  { %(Anna Weber <anna@x.de>), %(("Anna Weber" . "anna@x.de")), %((("Anna Weber" . "anna@x.de"))) },
  { %(anna@x.de), %(("" . "anna@x.de")), %((("" . "anna@x.de"))) },
  { %("Weber, Anna" <anna@x.de>), %(("Weber, Anna" . "anna@x.de")), %((("Weber, Anna" . "anna@x.de"))) },
  { %(anna@x.de (Anna Weber)), %(("Anna Weber" . "anna@x.de")), %((("Anna Weber" . "anna@x.de"))) },
  { %(), %(("" . "")), %((("" . ""))) },
  { %(<anna@x.de>), %(("" . "anna@x.de")), %((("" . "anna@x.de"))) },
  { %(Anna <anna@x.de>, bob@y.com, "C, D" <c@z.org>), %(("" . "")), %((("Anna" . "anna@x.de") ("" . "bob@y.com") ("C, D" . "c@z.org"))) },
  { %(  Anna   Weber  <  anna@x.de > ), %(("Anna Weber" . "anna@x.de")), %((("Anna Weber" . "anna@x.de"))) },
  { %(=?utf-8?q?J=C3=BCrgen?= <j@x.de>), %(("=?utf-8?q?J=C3=BCrgen?=" . "j@x.de")), %((("=?utf-8?q?J=C3=BCrgen?=" . "j@x.de"))) },
  { %(undisclosed-recipients:;), %(("" . "")), %((("" . ""))) },
  { %(Anna Weber), %(("" . "Anna")), %((("" . "Anna"))) },
]

private def scheme_string(s : String) : String
  %("#{s.gsub("\\", "\\\\").gsub("\"", "\\\"")}")
end

describe "(creme mail)" do
  CREME_MAIL_CASES.each do |header, one, all|
    it "reads #{header.inspect} as Python does" do
      w(%((parse-address #{scheme_string(header)}))).should eq(one)
      w(%((parse-addresses (list #{scheme_string(header)})))).should eq(all)
    end
  end

  it "joins several headers, skipping empty and missing ones after the first address" do
    w(%((parse-addresses (list "a@x.de" "" #f "B <b@y.de>")))).should eq(%((("" . "a@x.de") ("B" . "b@y.de"))))
    w(%((parse-addresses (list "team: a@x.de, B <b@y.de>;")))).should eq(%((("" . "a@x.de") ("B" . "b@y.de"))))
  end
end

describe "(creme mail) strict" do
  # Python 3.15's email.utils.parseaddr / getaddresses (strict) on each header
  [
    {"Anna Weber <anna@x.de>", "(\"Anna Weber\" . \"anna@x.de\")", "((\"Anna Weber\" . \"anna@x.de\"))"},
    {"\"Weber, Anna\" <anna@x.de>", "(\"Weber, Anna\" . \"anna@x.de\")", "((\"Weber, Anna\" . \"anna@x.de\"))"},
    {"anna@x.de (Anna Weber)", "(\"Anna Weber\" . \"anna@x.de\")", "((\"Anna Weber\" . \"anna@x.de\"))"},
    {"", "(\"\" . \"\")", "((\"\" . \"\"))"},
    {"team: a@x.de, b@y.de;", "(\"\" . \"\")", "((\"\" . \"a@x.de\") (\"\" . \"b@y.de\"))"},
    {"undisclosed-recipients:;", "(\"\" . \"\")", "((\"\" . \"\"))"},
    {"x@[1.2.3.4]", "(\"\" . \"\")", "((\"\" . \"\"))"},
    {"a@x.de (comment (nested)) ", "(\"comment nested\" . \"a@x.de\")", "((\"comment nested\" . \"a@x.de\"))"},
    {"a(b)c@x.de", "(\"b b\" . \"ac@x.de\")", "((\"b b\" . \"ac@x.de\"))"},
    {"<@route:a@x.de>", "(\"\" . \"a@x.de\")", "((\"\" . \"a@x.de\"))"},
    {"a@x.de b@y.de", "(\"\" . \"\")", "((\"\" . \"\"))"},
    {"Name <a@x.de> trailing", "(\"\" . \"\")", "((\"\" . \"\"))"},
    {"Anna \"the\" Weber <a@x.de>", "(\"Anna the Weber\" . \"a@x.de\")", "((\"Anna the Weber\" . \"a@x.de\"))"},
    {"\"a b\"@x.de", "(\"\" . \"\\\"a b\\\"@x.de\")", "((\"\" . \"\\\"a b\\\"@x.de\"))"},
    {"Anna\tWeber\t<a@x.de>", "(\"Anna Weber\" . \"a@x.de\")", "((\"Anna Weber\" . \"a@x.de\"))"},
    {"a@x.de)", "(\"\" . \"\")", "((\"\" . \"\"))"},
    {"=?utf-8?q?J=C3=BCrgen?= <j@x.de>", "(\"=?utf-8?q?J=C3=BCrgen?=\" . \"j@x.de\")", "((\"=?utf-8?q?J=C3=BCrgen?=\" . \"j@x.de\"))"},
    {"Anna Weber", "(\"\" . \"Anna\")", "((\"\" . \"Anna\"))"},
    {"a@x.de (Anna) <b@y.de>", "(\"\" . \"\")", "((\"\" . \"\"))"},
    {"\"q\\\"n\" <q@x.de>", "(\"q\\\"n\" . \"q@x.de\")", "((\"q\\\"n\" . \"q@x.de\"))"},
  ].each do |header, one, all|
    it "reads #{header.inspect} as Python's strict parser does" do
      w(%((parse-address-strict #{scheme_string(header)}))).should eq(one)
      w(%((parse-addresses-strict (list #{scheme_string(header)})))).should eq(all)
    end
  end

  [
    {["a@x.de", "", "", "B <b@y.de>"] of String, "((\"\" . \"\"))"},
    {["a@x.de", "", "B <b@y.de>"] of String, "((\"\" . \"a@x.de\") (\"\" . \"\") (\"B\" . \"b@y.de\"))"},
    {["", "a@x.de"] of String, "((\"\" . \"\") (\"\" . \"a@x.de\"))"},
    {["a@x.de", "(unbalanced"] of String, "((\"\" . \"\"))"},
  ].each do |headers, all|
    it "joins #{headers.inspect} as getaddresses does, counting the commas" do
      w(%((parse-addresses-strict (list #{headers.map { |header| scheme_string(header) }.join(" ")})))).should eq(all)
    end
  end
end
