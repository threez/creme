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

describe "(creme mail) strip-quoted-reply and automated-mail-signs" do
  it "keeps the sender's own text of a reply" do
    {
      %("Thanks, done.\\n\\nBest\\nVL\\n-- \\nSig line\\n\\nOn Wed, Dec 16, 2026 at 9:00 AM Anna <a@x.de> wrote:\\n> question?") => %("Thanks, done.\\n\\nBest\\nVL"),
      %("Ok!\\n\\nAm Mi., 16. Dez. 2026 um 09:00 Uhr schrieb Anna Weber <\\na@x.de>:\\n> Frage")                                 => %("Ok!"),
      %("See below\\n\\n-----Original Message-----\\nFrom: x\\nSent: y")                                                         => %("See below"),
      %("Fwd note\\n\\n---------- Forwarded message ---------\\nFrom: x")                                                        => %("Fwd note"),
      %("Reply\\n\\nFrom: Anna Weber <a@x.de>\\nSent: Wednesday\\nTo: me")                                                       => %("Reply"),
      %("Reply\\n\\n________________\\nVon: Anna")                                                                               => %("Reply"),
      %("Nothing quoted here.\\nFrom: the start, it went well.")                                                                 => %("Nothing quoted here.\\nFrom: the start, it went well."),
      %("> q1\\nanswer 1\\n> q2\\nanswer 2\\n\\n> trailing\\n")                                                                  => %("answer 1\\nanswer 2"),
      %("")                                                                                                                      => %(""),
    }.each do |text, own|
      w("(strip-quoted-reply #{text})").should eq(own)
    end
    w(%((strip-quoted-reply "> q1\\nanswer 1\\n> q2\\nanswer 2\\n\\n> trailing\\n" 'inline #t))).should eq(%("> q1\\nanswer 1\\n> q2\\nanswer 2"))
    w(%((strip-quoted-reply "Thanks.\\n-- \\nSig" 'signature #t))).should eq(%("Thanks.\\n--\\nSig"))
  end

  it "names the signs of automated mail, in order" do
    w(%((automated-mail-signs '(("Auto-Submitted" . "auto-replied")) 'subject "Out of office: back Monday"))).should eq("(auto-reply)")
    w(%((automated-mail-signs '((x-github-reason . "mention") (list-id . "<r.github.com>") (precedence . "list")) 'from "notifications@github.com")))
      .should eq("(github list)")
    w(%((automated-mail-signs '(("X-JIRA-Fingerprint" . "a") ("Auto-Submitted" . "auto-generated")) 'from "jira@company.com")))
      .should eq("(jira automated)")
    {
      %('(("X-Confluence-Space" . "X")))                                                    => "confluence",
      %('() 'from "Calendar-Notification@google.com")                                       => "calendar",
      %('() 'from "anna@x.de" 'subject "Einladung: Planung")                                => "calendar",
      %('() 'from "anna@x.de" 'calendar-part #t)                                            => "calendar",
      %('() 'from "anna@x.de" 'subject "Termin mit Hinweis abgesagt: Planung")              => "calendar",
      %('(("Precedence" . "bulk")) 'from "news@shop.de")                                    => "bulk",
      %('() 'from "no-reply@accounts.google.com")                                           => "automated",
      %('() 'from "do_not_reply@shop.de")                                                   => "automated",
      %('() 'from "no_reply.billing@shop.de")                                               => "automated",
      %('() 'from "MAILER_DAEMON@mx.shop.de")                                               => "automated",
      %('() 'from "anna.noreplyer@x.de")                                                    => "#f",
      %('(("Auto-Submitted" . "no")) 'from "anna@x.de" 'subject "Re: Einladung zum Essen?") => "#f",
    }.each do |args, kind|
      w("(automated-mail-kind #{args})").should eq(kind)
    end
  end
end
