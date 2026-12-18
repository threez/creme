require "../../../spec_helper"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme data)) #{src}").write_string
end

describe "(creme data)" do
  it "reads JSON as plain data: symbol-keyed alists, lists, #f for null" do
    w(%((json->data "{\\"id\\":7,\\"tags\\":[\\"a\\",null],\\"ok\\":true,\\"none\\":null,\\"empty\\":{}}")))
      .should eq(%(((id . 7) (tags "a" #f) (ok . #t) (none . #f) (empty))))
  end

  it "object? tells an alist with symbol keys, and nullable turns #f into json-null" do
    w(%((list (object? '((a . 1))) (object? '()) (object? json-empty-object) (object? '(1 2)) (object? '((a . 1) 2)) (object? "x") (object? '((1 . 2)))))).should eq("(#t #f #f #f #f #f #f)")
    w(%((list (nullable 5) (eq? (nullable #f) json-null) (data->json (list (nullable #f) (nullable "x")))))).should eq(%((5 #t "[null,\\"x\\"]")))
  end

  it "reads JSON exactly with 'exact: null and {} come back as written" do
    w(<<-SCM).should eq(%(("{\\"a\\":null,\\"b\\":{},\\"c\\":[],\\"d\\":[{}],\\"e\\":false}" #t #t)))
      (let ((x (json->data "{\\"a\\":null,\\"b\\":{},\\"c\\":[],\\"d\\":[{}],\\"e\\":false}" 'exact)))
        (list (data->json x) (eq? (ref x 'a) json-null) (eq? (ref x 'b) json-empty-object)))
      SCM
    expect_raises(Creme::SchemeRuntimeError, /expected 'exact/) { w(%((json->data "{}" 'pretty))) }
  end

  it "writes json-null as null, #f as false, json-empty-object as {}, '() as []" do
    w(%((data->json (list (cons 'kind json-null) (cons 'ok #f))))).should eq(%("{\\"kind\\":null,\\"ok\\":false}"))
    w(%((data->json (list (cons 'a json-empty-object) (cons 'b '()))))).should eq(%("{\\"a\\":{},\\"b\\":[]}"))
  end

  it "writes plain data back as JSON" do
    w(%((data->json '((id . 7) (tags "a" "b") (none . #f))))).should eq(%("{\\"id\\":7,\\"tags\\":[\\"a\\",\\"b\\"],\\"none\\":false}"))
    w(%((data->json (list (list "Fix" 3) (cons "a" "b") (cons 'k "v") '())))).should eq(%("[[\\"Fix\\",3],[\\"a\\",\\"b\\"],{\\"k\\":\\"v\\"},[]]"))
    w(%((data->json '((a . 1)) 'pretty))).should eq(%("{\\n  \\"a\\": 1\\n}"))
  end

  it "round-trips what it reads" do
    w(%((data->json (json->data "{\\"a\\":[1,{\\"b\\":2.5}],\\"c\\":\\"x\\"}")))).should eq(%("{\\"a\\":[1,{\\"b\\":2.5}],\\"c\\":\\"x\\"}"))
  end

  it "rejects invalid JSON and a bad option" do
    expect_raises(Creme::SchemeError, /json->data: invalid json/) { w(%((json->data "{"))) }
    expect_raises(Creme::SchemeError, /'pretty/) { w(%((data->json 1 'loud))) }
  end

  it "looks things up with ref, by key, string key, index and - for _" do
    data = %((json->data "{\\"items\\":[{\\"id\\":1,\\"last_seen\\":5},{\\"id\\":2}]}"))
    w("(ref #{data} 'items 1 'id)").should eq("2")
    w("(ref #{data} \"items\" 0 'last-seen)").should eq("5")
    w("(ref #{data} 'items 5 'id)").should eq("#f")
    w("(ref #{data} 'nothing 'deeper)").should eq("#f")
    w("(ref #f 'a)").should eq("#f")
  end

  it "picks, filters, sets and drops keys" do
    w(%((pick '((a . 1) (b . 2) (c . 3)) 'c 'a 'z))).should eq("((c . 3) (a . 1) (z . #f))")
    w(%((where 'k "x" '(((k . "x") (n . 1)) ((k . "y") (n . 2)) ((k . "x") (n . 3)))))).should eq(%((((k . "x") (n . 1)) ((k . "x") (n . 3)))))
    w(%((put '((a . 1) (b . 2)) 'a 9))).should eq("((a . 9) (b . 2))")
    w(%((put '((a . 1)) 'b 2))).should eq("((a . 1) (b . 2))")
    w(%((put '((last_seen . 1)) 'last-seen 2))).should eq("((last_seen . 2))")
    w(%((put #f 'a 1))).should eq("((a . 1))")
    w(%((omit '((a . 1) (b . 2) (last_seen . 3)) 'a 'last-seen))).should eq("((b . 2))")
  end
end

describe "(creme data) numbers past the machine's" do
  it "reads integers past 64 bits exactly and floats past Float64 as infinities, as Python's json does" do
    w(%((json->data "[12345678901234567890, -9223372036854775809, 9223372036854775807, 1e400, -1e400, 1e-400, 2.5]")))
      .should eq("(12345678901234567890 -9223372036854775809 9223372036854775807 +inf.0 -inf.0 0.0 2.5)")
    w(%((exact? (car (json->data "[12345678901234567890]"))))).should eq("#t")
  end

  it "keeps a repeated key's first place and last value, and refuses what follows the value" do
    w(%((json->data "{\\"a\\":1,\\"b\\":2,\\"a\\":3}"))).should eq("((a . 3) (b . 2))")
    w(%((guard (e (#t (error-object-message e))) (json->data "[1] x"))))
      .should eq(%("json->data: invalid json: Unexpected char 'x' at line 1, column 5"))
  end

  it "json-object?, object-or-empty?, nullify and truthy" do
    w(%((list (json-object? '((a . 1))) (json-object? json-empty-object) (json-object? '()) (object-or-empty? '()) (object-or-empty? '(1))))).should eq("(#t #t #f #t #f)")
    w(%((data->json (nullify '((a . #f) (b 1 #f) (c . ((d . #f)))))))).should eq(%("{\\"a\\":null,\\"b\\":[1,null],\\"c\\":{\\"d\\":null}}"))
    w(%((list (truthy 5) (truthy "x") (truthy '(1)) (truthy #f) (truthy 0) (truthy 0.0) (truthy "") (truthy '()) (truthy json-null) (truthy json-empty-object)))).should eq(%((5 "x" (1) #f #f #f #f #f #f #f)))
  end
end
