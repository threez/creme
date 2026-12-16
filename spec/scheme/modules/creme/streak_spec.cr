require "../../../spec_helper"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme data) (creme streak)) #{src}").write_string
end

# Runs streak-update over a list of runs, each a results alist, at times
# t0, t0+step, ...; gives the reports of each run.
private def runs(runs : String, opts : String = "", step : Int32 = 600) : String
  w(<<-SCM)
    (let loop ((rs #{runs}) (state '()) (now 1700000000) (out '()))
      (if (null? rs)
          (reverse out)
          (call-with-values (lambda () (streak-update state (car rs) 'now now #{opts}))
            (lambda (state reports) (loop (cdr rs) state (+ now #{step}) (cons (map (lambda (r) (ref r 'failed_runs_in_a_row)) reports) out))))))
    SCM
end

describe "(creme streak)" do
  it "reports a source from its third failure in a row, then at most every 3 hours" do
    runs(%('(((a "x")) ((a "x")) ((a "x")) ((a "x")) ((a "x"))))).should eq("(() () (3) () ())")
    runs(%('(((a "x")) ((a "x")) ((a "x")) ((a "x")))), step: 4 * 3600).should eq("(() () (3) (4))")
  end

  it "starts over after a run that went well" do
    runs(%('(((a "x")) ((a "x")) ((a)) ((a "x")) ((a "x")) ((a "x"))))).should eq("(() () () () () (3))")
  end

  it "reports at once what the urgent? test says will not heal" do
    runs(%('(((a "auth")) ((b "x")))), %('urgent? (lambda (es) (member "auth" es)))).should eq("((1) ())")
  end

  it "keeps the first three errors and the source's name" do
    w(%((call-with-values (lambda () (streak-update '() '((gmail 1 2 3 4)) 'after 1 'now 1700000000)) (lambda (s r) (list s r)))))
      .should eq(%((((gmail (fails . 1) (reported_at . "2023-11-14T22:13+00:00"))) (((source . "gmail") (failed_runs_in_a_row . 1) (errors 1 2 3))))))
  end

  it "reads a report time written with another offset" do
    state = %('((a (fails . 5) (reported_at . "2023-11-14T23:13+01:00"))))
    w(%((call-with-values (lambda () (streak-update #{state} '((a "x")) 'now (+ 1700000000 3600))) (lambda (s r) (length r))))).should eq("0")
    w(%((call-with-values (lambda () (streak-update #{state} '((a "x")) 'now (+ 1700000000 10800))) (lambda (s r) (length r))))).should eq("1")
  end
end
