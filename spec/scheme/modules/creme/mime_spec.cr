require "../../../spec_helper"

# The expectations are the answers of Python's email package (3.15, policy.default), which (creme mime) takes as
# its definition; they were computed there and checked against this library when these examples were written.
private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme string) (creme regex) (creme mime)) #{src}").write_string
end

describe "(creme mime)" do
  describe "writing headers" do
    it "folds the subject \"documents Angebot Angebot Angebot SECA m\"" do
      w(<<-SCM).should eq("\"Subject: documents Angebot Angebot Angebot SECA meeting =?utf-8?q?Supercalif?=\\n =?utf-8?q?ragilisticexpialidocious-and-more-words-joined-together-without-a?=\\n =?utf-8?q?ny-space_meeting_=E2=82=AC_Supercalifragilisticexpialidocious-and?=\\n =?utf-8?q?-more-words-joined-together-without-any-space?= (urgent)\\n\"")
        (unstructured-header-folded "Subject" "documents Angebot Angebot Angebot SECA meeting Supercalifragilisticexpialidocious-and-more-words-joined-together-without-any-space meeting € Supercalifragilisticexpialidocious-and-more-words-joined-together-without-any-space (urgent)")
        SCM
    end

    it "folds the subject \"Re: Re: project the (urgent) 日本語 € SECA \"" do
      w(<<-SCM).should eq("\"Subject: Re: Re: project the (urgent) =?utf-8?b?5pel5pys6KqeIOKCrCBTRUNBIA==?=\\n =?utf-8?b?4oCTICh1cmdlbnQpIGRvY3VtZW50cyDigJMgeCBmw7xyIFN1cGVyY2FsaWZy?=\\n =?utf-8?q?agilisticexpialidocious-and-more-words-joined-together-without-an?=\\n =?utf-8?q?y-space?= Q4 Angebot 2026 x\\n\"")
        (unstructured-header-folded "Subject" "Re: Re: project the (urgent) 日本語 € SECA – (urgent) documents – x für Supercalifragilisticexpialidocious-and-more-words-joined-together-without-any-space Q4 Angebot 2026 x")
        SCM
    end

    it "folds the subject \"Angebot  meeting  x Grüße 日本語 – meeting \"" do
      w(<<-SCM).should eq("\"Subject: Angebot  meeting  x =?utf-8?b?R3LDvMOfZSDml6XmnKzoqp4g4oCTIG1lZXRp?=\\n =?utf-8?b?bmcg0J/RgNC40LLQtdGCIEdyw7zDn2UgU3VwZXJjYWxpZnJhZ2lsaXN0aWNleHBp?=\\n =?utf-8?q?alidocious-and-more-words-joined-together-without-any-space?=\\n\"")
        (unstructured-header-folded "Subject" "Angebot  meeting  x Grüße 日本語 – meeting Привет Grüße Supercalifragilisticexpialidocious-and-more-words-joined-together-without-any-space")
        SCM
    end

    it "folds the subject \"Planung  café  documents documents SECA \"" do
      w(<<-SCM).should eq("\"Subject: Planung  =?utf-8?q?caf=C3=A9__documents_documents_SECA_Angebot_?=\\n =?utf-8?q?=E2=82=AC_SECA_=28urgent=29_documents_project_a_Supercalifragilis?=\\n =?utf-8?q?ticexpialidocious-and-more-words-joined-together-without-any-spac?=\\n =?utf-8?q?e?=\\n\"")
        (unstructured-header-folded "Subject" "Planung  café  documents documents SECA Angebot € SECA (urgent) documents project a Supercalifragilisticexpialidocious-and-more-words-joined-together-without-any-space")
        SCM
    end

    it "folds the subject \"SECA Planung Q4 café documents meeting 2\"" do
      w(<<-SCM).should eq("\"Subject: SECA Planung Q4 =?utf-8?q?caf=C3=A9_documents_meeting_2026_caf?=\\n =?utf-8?q?=C3=A9_f=C3=BCr_na=C3=AFve_Planung_Re=3A_x_meeting_x_a_f=C3=BCr?=\\n the project =?utf-8?q?caf=C3=A9?= SECA\\n\"")
        (unstructured-header-folded "Subject" "SECA Planung Q4 café documents meeting 2026 café für naïve Planung Re: x meeting x a für the project café SECA")
        SCM
    end

    it "folds the subject \"Angebot  2026  (urgent) Planung the 😀 me\"" do
      w(<<-SCM).should eq("\"Subject: Angebot  2026  (urgent) Planung the =?utf-8?q?=F0=9F=98=80?= meeting\\n (urgent) Re: Angebot a the Re: Q4 =?utf-8?q?Supercalifragilisticexpialidoci?=\\n =?utf-8?q?ous-and-more-words-joined-together-without-any-space?= Q4\\n\"")
        (unstructured-header-folded "Subject" "Angebot  2026  (urgent) Planung the 😀 meeting (urgent) Re: Angebot a the Re: Q4 Supercalifragilisticexpialidocious-and-more-words-joined-together-without-any-space Q4")
        SCM
    end

    it "folds the subject \"€ meeting 2026 a x the SECA Re: Müller p\"" do
      w(<<-SCM).should eq("\"Subject: =?utf-8?q?=E2=82=AC_meeting_2026_a_x_the_SECA_Re=3A_M=C3=BCller?=\\n project Q4 =?utf-8?q?=E2=82=AC_Angebot_project_x_Re=3A_Planung_=28urgent=29?=\\n =?utf-8?b?INCf0YDQuNCy0LXRgg==?= 2026\\n\"")
        (unstructured-header-folded "Subject" "€ meeting 2026 a x the SECA Re: Müller project Q4 € Angebot project x Re: Planung (urgent) Привет 2026")
        SCM
    end

    it "folds the subject \"Straße a ÄÖÜäöüß Planung (urgent) (urgen\"" do
      w(<<-SCM).should eq("\"Subject: =?utf-8?b?U3RyYcOfZSBhIMOEw5bDnMOkw7bDvMOf?= Planung (urgent)\\n (urgent) =?utf-8?q?Supercalifragilisticexpialidocious-and-more-words-joined?=\\n =?utf-8?q?-together-without-any-space_Supercalifragilisticexpialidocious-an?=\\n =?utf-8?q?d-more-words-joined-together-without-any-space_=E2=82=AC_project_?=\\n =?utf-8?q?Stra=C3=9Fe?= Angebot x documents\\n\"")
        (unstructured-header-folded "Subject" "Straße a ÄÖÜäöüß Planung (urgent) (urgent) Supercalifragilisticexpialidocious-and-more-words-joined-together-without-any-space Supercalifragilisticexpialidocious-and-more-words-joined-together-without-any-space € project Straße Angebot x documents")
        SCM
    end

    it "folds an address list of 4 (very.long.local.part.address@subdomain.example-company.com)" do
      w(<<-SCM).should eq("(\"To: very.long.local.part.address@subdomain.example-company.com,\\n \\\"Dr. Jane O'Neil-Smith\\\"\\n <very.long.local.part.address@subdomain.example-company.com>,\\n very.long.local.part.address@subdomain.example-company.com,\\n \\\"Dr. Jane O'Neil-Smith\\\" <a@x.de>\\n\" \"very.long.local.part.address@subdomain.example-company.com, \\\"Dr. Jane O'Neil-Smith\\\" <very.long.local.part.address@subdomain.example-company.com>, very.long.local.part.address@subdomain.example-company.com, \\\"Dr. Jane O'Neil-Smith\\\" <a@x.de>\")")
        (list (address-header-folded "To" (list (cons "" "very.long.local.part.address@subdomain.example-company.com") (cons "Dr. Jane O'Neil-Smith" "very.long.local.part.address@subdomain.example-company.com") (cons "" "very.long.local.part.address@subdomain.example-company.com") (cons "Dr. Jane O'Neil-Smith" "a@x.de"))) (address-display (list (cons "" "very.long.local.part.address@subdomain.example-company.com") (cons "Dr. Jane O'Neil-Smith" "very.long.local.part.address@subdomain.example-company.com") (cons "" "very.long.local.part.address@subdomain.example-company.com") (cons "Dr. Jane O'Neil-Smith" "a@x.de"))))
        SCM
    end

    it "folds an address list of 7 (a@x.de)" do
      w(<<-SCM).should eq("(\"To: a@x.de, \\\"Firstname Lastname\\\" <b@y.org>,\\n very.long.local.part.address@subdomain.example-company.com,\\n very.long.local.part.address@subdomain.example-company.com, =?utf-8?q??=\\n =?utf-8?q?=C3=84rger_=C3=96sterreich_=C3=9Cberall?= Mit Einem Langen Namen\\n Der Weitergeht Bis Zum Ende <b@y.org>,\\n =?utf-8?q?J=C3=B6rg_M=C3=BCller?= <anna.weber@partner.example>,\\n \\\"Anna Weber\\\" <anna.weber@partner.example>\\n\" \"a@x.de, Firstname Lastname <b@y.org>, very.long.local.part.address@subdomain.example-company.com, very.long.local.part.address@subdomain.example-company.com, Ärger Österreich Überall Mit Einem Langen Namen Der Weitergeht Bis Zum Ende <b@y.org>, Jörg Müller <anna.weber@partner.example>, Anna Weber <anna.weber@partner.example>\")")
        (list (address-header-folded "To" (list (cons "" "a@x.de") (cons "Firstname Lastname" "b@y.org") (cons "" "very.long.local.part.address@subdomain.example-company.com") (cons "" "very.long.local.part.address@subdomain.example-company.com") (cons "Ärger Österreich Überall Mit Einem Langen Namen Der Weitergeht Bis Zum Ende" "b@y.org") (cons "Jörg Müller" "anna.weber@partner.example") (cons "Anna Weber" "anna.weber@partner.example"))) (address-display (list (cons "" "a@x.de") (cons "Firstname Lastname" "b@y.org") (cons "" "very.long.local.part.address@subdomain.example-company.com") (cons "" "very.long.local.part.address@subdomain.example-company.com") (cons "Ärger Österreich Überall Mit Einem Langen Namen Der Weitergeht Bis Zum Ende" "b@y.org") (cons "Jörg Müller" "anna.weber@partner.example") (cons "Anna Weber" "anna.weber@partner.example"))))
        SCM
    end

    it "folds an address list of 8 (anna.weber@partner.example)" do
      w(<<-SCM).should eq("(\"To: \\\"Bob\\\" <anna.weber@partner.example>, a@x.de, \\\"Bob\\\" <a@x.de>,\\n =?utf-8?q?Fran=C3=A7ois?= Dupont <b@y.org>, a@x.de, \\\"Anna Weber\\\" <b@y.org>,\\n =?utf-8?q?Fran=C3=A7ois?= Dupont <anna.weber@partner.example>,\\n =?utf-8?q?Fran=C3=A7ois?= Dupont <b@y.org>\\n\" \"Bob <anna.weber@partner.example>, a@x.de, Bob <a@x.de>, François Dupont <b@y.org>, a@x.de, Anna Weber <b@y.org>, François Dupont <anna.weber@partner.example>, François Dupont <b@y.org>\")")
        (list (address-header-folded "To" (list (cons "Bob" "anna.weber@partner.example") (cons "" "a@x.de") (cons "Bob" "a@x.de") (cons "François Dupont" "b@y.org") (cons "" "a@x.de") (cons "Anna Weber" "b@y.org") (cons "François Dupont" "anna.weber@partner.example") (cons "François Dupont" "b@y.org"))) (address-display (list (cons "Bob" "anna.weber@partner.example") (cons "" "a@x.de") (cons "Bob" "a@x.de") (cons "François Dupont" "b@y.org") (cons "" "a@x.de") (cons "Anna Weber" "b@y.org") (cons "François Dupont" "anna.weber@partner.example") (cons "François Dupont" "b@y.org"))))
        SCM
    end

    it "folds an address list of 8 (anna.weber@partner.example)" do
      w(<<-SCM).should eq("(\"To: =?utf-8?q?Zo=C3=AB?= <anna.weber@partner.example>,\\n \\\"Anna Weber\\\" <very.long.local.part.address@subdomain.example-company.com>,\\n =?utf-8?q?=C3=84rger_=C3=96sterreich_=C3=9Cberall?= Mit Einem Langen Namen\\n Der Weitergeht Bis Zum Ende\\n <very.long.local.part.address@subdomain.example-company.com>, a@x.de,\\n very.long.local.part.address@subdomain.example-company.com,\\n anna.weber@partner.example,\\n very.long.local.part.address@subdomain.example-company.com, =?utf-8?q?Fran?=\\n =?utf-8?q?=C3=A7ois?= Dupont\\n <very.long.local.part.address@subdomain.example-company.com>\\n\" \"Zoë <anna.weber@partner.example>, Anna Weber <very.long.local.part.address@subdomain.example-company.com>, Ärger Österreich Überall Mit Einem Langen Namen Der Weitergeht Bis Zum Ende <very.long.local.part.address@subdomain.example-company.com>, a@x.de, very.long.local.part.address@subdomain.example-company.com, anna.weber@partner.example, very.long.local.part.address@subdomain.example-company.com, François Dupont <very.long.local.part.address@subdomain.example-company.com>\")")
        (list (address-header-folded "To" (list (cons "Zoë" "anna.weber@partner.example") (cons "Anna Weber" "very.long.local.part.address@subdomain.example-company.com") (cons "Ärger Österreich Überall Mit Einem Langen Namen Der Weitergeht Bis Zum Ende" "very.long.local.part.address@subdomain.example-company.com") (cons "" "a@x.de") (cons "" "very.long.local.part.address@subdomain.example-company.com") (cons "" "anna.weber@partner.example") (cons "" "very.long.local.part.address@subdomain.example-company.com") (cons "François Dupont" "very.long.local.part.address@subdomain.example-company.com"))) (address-display (list (cons "Zoë" "anna.weber@partner.example") (cons "Anna Weber" "very.long.local.part.address@subdomain.example-company.com") (cons "Ärger Österreich Überall Mit Einem Langen Namen Der Weitergeht Bis Zum Ende" "very.long.local.part.address@subdomain.example-company.com") (cons "" "a@x.de") (cons "" "very.long.local.part.address@subdomain.example-company.com") (cons "" "anna.weber@partner.example") (cons "" "very.long.local.part.address@subdomain.example-company.com") (cons "François Dupont" "very.long.local.part.address@subdomain.example-company.com"))))
        SCM
    end

    it "folds an address list of 6 (very.long.local.part.address@subdomain.example-company.com)" do
      w(<<-SCM).should eq("(\"To: =?utf-8?q?=C3=84rger_=C3=96sterreich_=C3=9Cberall?= Mit Einem Langen Namen\\n Der Weitergeht Bis Zum Ende\\n <very.long.local.part.address@subdomain.example-company.com>, \\\"A Very Long\\n Display Name That Goes On And On And On For Quite A While Indeed\\\" <b@y.org>,\\n b@y.org, anna.weber@partner.example, a@x.de, \\\"Firstname Lastname\\\" <a@x.de>\\n\" \"Ärger Österreich Überall Mit Einem Langen Namen Der Weitergeht Bis Zum Ende <very.long.local.part.address@subdomain.example-company.com>, A Very Long Display Name That Goes On And On And On For Quite A While Indeed <b@y.org>, b@y.org, anna.weber@partner.example, a@x.de, Firstname Lastname <a@x.de>\")")
        (list (address-header-folded "To" (list (cons "Ärger Österreich Überall Mit Einem Langen Namen Der Weitergeht Bis Zum Ende" "very.long.local.part.address@subdomain.example-company.com") (cons "A Very Long Display Name That Goes On And On And On For Quite A While Indeed" "b@y.org") (cons "" "b@y.org") (cons "" "anna.weber@partner.example") (cons "" "a@x.de") (cons "Firstname Lastname" "a@x.de"))) (address-display (list (cons "Ärger Österreich Überall Mit Einem Langen Namen Der Weitergeht Bis Zum Ende" "very.long.local.part.address@subdomain.example-company.com") (cons "A Very Long Display Name That Goes On And On And On For Quite A While Indeed" "b@y.org") (cons "" "b@y.org") (cons "" "anna.weber@partner.example") (cons "" "a@x.de") (cons "Firstname Lastname" "a@x.de"))))
        SCM
    end

    it "folds an address list of 6 (very.long.local.part.address@subdomain.example-company.com)" do
      w(<<-SCM).should eq("(\"To: \\\"Firstname Lastname\\\"\\n <very.long.local.part.address@subdomain.example-company.com>,\\n =?utf-8?q?Zo=C3=AB?= <b@y.org>, \\\"Firstname Lastname\\\" <a@x.de>, b@y.org,\\n a@x.de, =?utf-8?q?Jos=C3=A9_Mar=C3=ADa?=\\n <very.long.local.part.address@subdomain.example-company.com>\\n\" \"Firstname Lastname <very.long.local.part.address@subdomain.example-company.com>, Zoë <b@y.org>, Firstname Lastname <a@x.de>, b@y.org, a@x.de, José María <very.long.local.part.address@subdomain.example-company.com>\")")
        (list (address-header-folded "To" (list (cons "Firstname Lastname" "very.long.local.part.address@subdomain.example-company.com") (cons "Zoë" "b@y.org") (cons "Firstname Lastname" "a@x.de") (cons "" "b@y.org") (cons "" "a@x.de") (cons "José María" "very.long.local.part.address@subdomain.example-company.com"))) (address-display (list (cons "Firstname Lastname" "very.long.local.part.address@subdomain.example-company.com") (cons "Zoë" "b@y.org") (cons "Firstname Lastname" "a@x.de") (cons "" "b@y.org") (cons "" "a@x.de") (cons "José María" "very.long.local.part.address@subdomain.example-company.com"))))
        SCM
    end

    it "folds References and In-Reply-To" do
      w(<<-SCM).should eq("(\"References: <0.abcdefghij0@mail.example-company.com>\\n <1.abcdefghij1@mail.example-company.com>\\n <2.abcdefghij2@mail.example-company.com>\\n <3.abcdefghij3@mail.example-company.com>\\n <4.abcdefghij4@mail.example-company.com>\\n <5.abcdefghij5@mail.example-company.com>\\n\" \"In-Reply-To: <0.abcdefghij0@mail.example-company.com>\\n\")")
        (list (msgid-header-folded "References" (list "<0.abcdefghij0@mail.example-company.com>" "<1.abcdefghij1@mail.example-company.com>" "<2.abcdefghij2@mail.example-company.com>" "<3.abcdefghij3@mail.example-company.com>" "<4.abcdefghij4@mail.example-company.com>" "<5.abcdefghij5@mail.example-company.com>")) (msgid-header-folded "In-Reply-To" (list "<0.abcdefghij0@mail.example-company.com>")))
        SCM
    end
  end

  describe "encoding text parts" do
    it "encodes a 7bit text part" do
      w(<<-'SCM').should eq("(\"7bit\" \"Hallo Anna,\\n\")")
        (let-values (((cte payload) (text-part-encode "Hallo Anna,\n"))) (list cte payload))
        SCM
    end

    it "encodes a base64 text part" do
      w(<<-'SCM').should eq("(\"base64\" \"bGluZSB3aXRoID0gc2lnbiBhbmQgw7xuw69jw7Zkw6kgbGluZSB3aXRoID0gc2lnbiBhbmQgw7xu\\nw69jw7Zkw6kgbGluZSB3aXRoID0gc2lnbiBhbmQgw7xuw69jw7Zkw6kgbGluZSB3aXRoID0gc2ln\\nbiBhbmQgw7xuw69jw7Zkw6kgCnRyYWlsaW5nIHRhYgkK\\n\")")
        (let-values (((cte payload) (text-part-encode "line with = sign and ünïcödé line with = sign and ünïcödé line with = sign and ünïcödé line with = sign and ünïcödé \ntrailing tab\t"))) (list cte payload))
        SCM
    end

    it "encodes a base64 text part" do
      w(<<-'SCM').should eq("(\"base64\" \"C3Z0CuKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKC\\nrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKC\\nrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKC\\nrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKCrOKC\\nrOKCrOKCrOKCrOKCrOKCrArDvMO8w7zDvMO8w7zDvMO8w7zDvMO8w7zDvMO8w7zDvMO8w7zDvMO8\\nw7zDvMO8w7zDvMO8w7zDvMO8w7zDvMO8w7zDvMO8w7zDvMO8w7wK\\n\")")
        (let-values (((cte payload) (text-part-encode "\xb;vt\n€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€€\nüüüüüüüüüüüüüüüüüüüüüüüüüüüüüüüüüüüüüüü"))) (list cte payload))
        SCM
    end

    it "encodes a quoted-printable text part" do
      w(<<-'SCM').should eq("(\"quoted-printable\" \"a=3Db\\n\\nzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz=\\nzz\\n\")")
        (let-values (((cte payload) (text-part-encode "a=b\n\nzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz"))) (list cte payload))
        SCM
    end

    it "encodes a 8bit text part" do
      w(<<-'SCM').should eq("(\"8bit\" \"xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx\\nGrüße\\tTab\\ntrailing tab\\t\\n\")")
        (let-values (((cte payload) (text-part-encode "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx\nGrüße\tTab\ntrailing tab\t"))) (list cte payload))
        SCM
    end

    it "encodes a 8bit text part" do
      w(<<-'SCM').should eq("(\"8bit\" \"Grüße\\tTab\\n\")")
        (let-values (((cte payload) (text-part-encode "Grüße\tTab"))) (list cte payload))
        SCM
    end

    it "encodes a 7bit text part" do
      w(<<-'SCM').should eq("(\"7bit\" \"a=b\\n\u000bvt\\n\u000bvt\\n\")")
        (let-values (((cte payload) (text-part-encode "a=b\n\xb;vt\n\xb;vt"))) (list cte payload))
        SCM
    end

    it "encodes a quoted-printable text part" do
      w(<<-'SCM').should eq("(\"quoted-printable\" \"zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz=\\nzz\\ndanke f=C3=BCr die Unterlagen.\\n\")")
        (let-values (((cte payload) (text-part-encode "zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz\ndanke für die Unterlagen."))) (list cte payload))
        SCM
    end
  end

  describe "reading messages" do
    it "reads a multipart/mixed message: encoded words, quoted-printable, base64, RFC 2231" do
      w(<<-'SCM').should eq("(((\"From\" \"Jürgen Müller <j@x.example>, \\\"Weber, Anna\\\" <anna@y.example>\") (\"To\" \"undisclosed-recipients:;\") (\"Subject\" \"Grüße aus Köln  und mehr\") (\"Date\" \"Mon, 14 Dec 2026 09:30:00 +0100\") (\"Message-ID\" \"<abc@x.example>\") (\"MIME-Version\" \"1.0\") (\"Content-Type\" \"multipart/mixed; boundary=\\\"XX\\\"\")) ((\"multipart/mixed\" #f #f #f) (\"text/plain\" #f #f \"iso-8859-1\" 29 \"Schöne Grüße, noch eine Zeile\") (\"text/html\" #f #f \"utf-8\" 25 \"<p>Grüße &amp; mehr</p>\") (\"application/pdf\" \"attachment\" \"résumé.pdf\" #f 256)))")
        (let ((msg (parse-message "From: =?utf-8?q?J=C3=BCrgen_M=C3=BCller?= <j@x.example>, \"Weber, Anna\" <anna@y.example>\r\nTo: undisclosed-recipients:;\r\nSubject: =?iso-8859-1?q?Gr=FC=DFe?= aus =?utf-8?b?S8O2bG4=?=\r\n  und mehr\r\nDate: Mon, 14 Dec 2026 9:30:00 +0100\r\nMessage-ID: <abc@x.example>\r\nMIME-Version: 1.0\r\nContent-Type: multipart/mixed; boundary=\"XX\"\r\n\r\npreamble\r\n--XX\r\nContent-Type: text/plain; charset=iso-8859-1\r\nContent-Transfer-Encoding: quoted-printable\r\n\r\nSch=F6ne Gr=FC=DFe,=\r\n noch eine Zeile\r\n--XX\r\nContent-Type: text/html; charset=\"utf-8\"\r\nContent-Transfer-Encoding: base64\r\n\r\nPHA+R3LDvMOfZSAmYW1wOyBtZWhyPC9wPg==\r\n--XX\r\nContent-Type: application/pdf; name=\"x.pdf\"\r\nContent-Disposition: attachment; filename*=UTF-8''r%C3%A9sum%C3%A9.pdf\r\nContent-Transfer-Encoding: base64\r\n\r\nAAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8gISIjJCUmJygpKissLS4vMDEyMzQ1Njc4\r\nOTo7PD0+P0BBQkNERUZHSElKS0xNTk9QUVJTVFVWV1hZWltcXV5fYGFiY2RlZmdoaWprbG1ub3Bx\r\ncnN0dXZ3eHl6e3x9fn+AgYKDhIWGh4iJiouMjY6PkJGSk5SVlpeYmZqbnJ2en6ChoqOkpaanqKmq\r\nq6ytrq+wsbKztLW2t7i5uru8vb6/wMHCw8TFxsfIycrLzM3Oz9DR0tPU1dbX2Nna29zd3t/g4eLj\r\n5OXm5+jp6uvs7e7v8PHy8/T19vf4+fr7/P3+/w==\r\n--XX--\r\nepilogue\r\n")))
          (list (map (lambda (h) (list (car h) (header-display (car h) (cdr h)))) (part-headers msg))
                (map (lambda (p)
                       (append (list (part-content-type p) (part-content-disposition p) (part-filename p) (part-charset p))
                               (if (part-multipart? p)
                                   '()
                                   (cons (part-payload-length p)
                                         (if (string-prefix? (part-content-type p) "text/")
                                             (list (guard (e ((mime-error? e) (symbol->string (mime-error-kind e)))) (part-text p)))
                                             '())))))
                     (walk-parts msg))))
        SCM
    end

    it "reads raw UTF-8 in a header and a windows-1252 body without Content-Type" do
      w(<<-'SCM').should eq("(((\"From\" \"Bob <bob@z.example>\") (\"Subject\" \"Grüße roh\") (\"Date\" \"Tue, 15 Dec 2026 23:59:59 -0000\")) ((\"text/plain\" #f #f #f 20 \"Preis 5 � � fertig\\r\\n\")))")
        (let ((msg (parse-message "From: Bob <bob@z.example>\r\nSubject: GrÃ¼Ã\x9f;e roh\r\nDate: Tue, 15 Dec 2026 23:59:59 -0000\r\n\r\nPreis 5 \x80; \x96; fertig\r\n")))
          (list (map (lambda (h) (list (car h) (header-display (car h) (cdr h)))) (part-headers msg))
                (map (lambda (p)
                       (append (list (part-content-type p) (part-content-disposition p) (part-filename p) (part-charset p))
                               (if (part-multipart? p)
                                   '()
                                   (cons (part-payload-length p)
                                         (if (string-prefix? (part-content-type p) "text/")
                                             (list (guard (e ((mime-error? e) (symbol->string (mime-error-kind e)))) (part-text p)))
                                             '())))))
                     (walk-parts msg))))
        SCM
    end

    it "reads an alternative without its close boundary, message/rfc822 inside, an unknown charset" do
      w(<<-'SCM').should eq("(((\"Content-Type\" \"multipart/alternative; boundary=\\\"b1\\\"\") (\"Subject\" \"ohne Ende\")) ((\"multipart/alternative\" #f #f #f) (\"text/plain\" #f #f \"windows-1252\" 15 \"Ärger “zitiert”\") (\"message/rfc822\" #f #f #f) (\"text/plain\" #f #f #f 12 \"innerer Text\") (\"text/plain\" #f #f \"x-unknown-charset\" 3 \"unknown-charset\")))")
        (let ((msg (parse-message "Content-Type: multipart/alternative; boundary=b1\r\nSubject: =?utf-8?q?ohne_Ende?=\r\n\r\n--b1\r\nContent-Type: text/plain; charset=windows-1252\r\nContent-Transfer-Encoding: 8bit\r\n\r\nÄrger \x93;zitiert\x94;\r\n--b1\r\nContent-Type: message/rfc822\r\n\r\nSubject: innen\r\nContent-Type: text/plain\r\n\r\ninnerer Text\r\n--b1\r\nContent-Type: text/plain; charset=x-unknown-charset\r\n\r\nabc\r\n")))
          (list (map (lambda (h) (list (car h) (header-display (car h) (cdr h)))) (part-headers msg))
                (map (lambda (p)
                       (append (list (part-content-type p) (part-content-disposition p) (part-filename p) (part-charset p))
                               (if (part-multipart? p)
                                   '()
                                   (cons (part-payload-length p)
                                         (if (string-prefix? (part-content-type p) "text/")
                                             (list (guard (e ((mime-error? e) (symbol->string (mime-error-kind e)))) (part-text p)))
                                             '())))))
                     (walk-parts msg))))
        SCM
    end
  end

  describe "decoding" do
    it "decodes quoted-printable" do
      w(<<-'SCM').should eq("\"a=bcÃ¼d =ZZ\"")
        (bytes->latin1 (qp-decode "a=3Db=\r\nc=C3=BC=\nd =ZZ"))
        SCM
    end

    it "decodes base64 leniently: YWJj" do
      w(<<-SCM).should eq("\"abc\"")
        (bytes->latin1 (base64-decode-lenient "YWJj"))
        SCM
    end

    it "decodes base64 leniently: YWJjZA" do
      w(<<-SCM).should eq("\"abcd\"")
        (bytes->latin1 (base64-decode-lenient "YWJjZA"))
        SCM
    end

    it "decodes base64 leniently: YW Jj ZA==" do
      w(<<-SCM).should eq("\"abcd\"")
        (bytes->latin1 (base64-decode-lenient "YW Jj ZA=="))
        SCM
    end

    it "decodes base64 leniently: Y" do
      w(<<-SCM).should eq("\"Y\"")
        (bytes->latin1 (base64-decode-lenient "Y"))
        SCM
    end

    it "decodes base64 leniently: !!!!" do
      w(<<-SCM).should eq("\"\"")
        (bytes->latin1 (base64-decode-lenient "!!!!"))
        SCM
    end

    it "decodes the encoded words of a header" do
      w(<<-SCM).should eq("\"Jürgen Weber äab\"")
        (decode-header-words "=?utf-8?q?J=C3=BCrgen?= Weber =?iso-8859-1?b?5A==?= =?utf-8?q?a?= =?utf-8?q?b?=")
        SCM
    end

    it "decodes charsets, invalid bytes replaced" do
      w(<<-'SCM').should eq("(\"€“x�\" \"€\" \"a�bü\")")
        (list (charset-decode (latin1->bytes "\x80;\x93;x\x9d;") "windows-1252") (charset-decode (latin1->bytes "\xa4;") "ISO-8859-15") (utf8-decode (latin1->bytes "a\xff;b\xc3;\xbc;")))
        SCM
    end
  end

  it "reads bytes as Latin-1 text, also long runs with bytes above 127 in them" do
    w(<<-SCM).should eq(%((5005 (195 164 255 0 128) #t "ü" 3000)))
      (let* ((ascii (string->utf8 (make-string 2500 (integer->char 97))))
             (bv (bytevector-append ascii (bytevector 195 164 255 0 128) ascii))
             (s (bytes->latin1 bv))
             (back (latin1->bytes s)))
        (list (string-length s)
              (map char->integer (string->list (substring s 2500 2505)))
              (equal? back bv)
              (utf8-decode (latin1->bytes (bytes->latin1 (string->utf8 "aü") 1 3)))
              (string-length (bytes->latin1 bv 2000 5000))))
      SCM
  end

  it "raises a mime error for a charset it does not know" do
    w(<<-SCM).should eq(%((unknown-charset "unknown encoding: x-nope")))
      (guard (e ((mime-error? e) (list (mime-error-kind e) (mime-error-message e))))
        (charset-decode (bytevector 97) "x-nope"))
      SCM
  end

  it "writes a multipart/alternative message that reads back" do
    w(<<-'SCM').should eq(%((#t ("multipart/alternative" "text/plain" "text/html") ("Grüße\\n" "<p>Grüße</p>\\n"))))
      (let* ((text (alternative-message (unstructured-header-folded "Subject" "Grüße") "Grüße\n" "<p>Grüße</p>\n"))
             (msg (parse-message (bytes->latin1 (string->utf8 text)))))
        (list (and (regexp-matches? (regexp "^Subject: =\\?utf-8\\?q\\?Gr=C3=BC=C3=9Fe\\?=\nMIME-Version: 1\\.0\nContent-Type: multipart/alternative;\n boundary=\"===============[0-9]{19}==\"\n\n") text) #t)
              (map part-content-type (walk-parts msg))
              (map part-text (cdr (walk-parts msg)))))
      SCM
  end

  it "makes dates, message ids and boundaries" do
    w(<<-SCM).should eq(%((#t #t #t)))
      (list (regexp-matches? (regexp "^[A-Z][a-z]{2}, [0-9]{2} [A-Z][a-z]{2} [0-9]{4} [0-9]{2}:[0-9]{2}:[0-9]{2} [+-][0-9]{4}\\\\z") (mail-date))
            (regexp-matches? (regexp "^<[0-9]+\\\\.[0-9]+\\\\.[0-9]+@x\\\\.example>\\\\z") (make-message-id "x.example"))
            (regexp-matches? (regexp "^={15}[0-9]{19}==\\\\z") (make-boundary)))
      SCM
  end
end

describe "(creme mime) alternative-message with a list of parts" do
  it "writes any number of text parts that read back" do
    w(<<-'SCM').should eq(%((("multipart/alternative" "text/plain" "text/vnd.google.email-reaction+json" "text/html") ("Reacted with 👍\\n" "{\\"emoji\\":\\"👍\\",\\"version\\":1}\\n" "<p>Reacted with 👍</p>\\n") #f)))
      (let* ((text (alternative-message "Subject: Re: x\n"
                                        '(("plain" . "Reacted with 👍") ("vnd.google.email-reaction+json" . "{\"emoji\":\"👍\",\"version\":1}")
                                          ("html" . "<p>Reacted with 👍</p>"))))
             (msg (parse-message (bytes->latin1 (string->utf8 text)))))
        (list (map part-content-type (walk-parts msg))
              (map part-text (cdr (walk-parts msg)))
              (regexp-matches? (regexp "\n\nMIME-Version") text)))
      SCM
  end
end
