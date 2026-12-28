require "../../../spec_helper"

private def w(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, "(import (scheme base) (creme data) (creme mcp-client)) #{src}").write_string
end

private SERVER = File.expand_path("../../../fixtures/fake_mcp_server.sh", __DIR__)

private def with_client(body : String, timeout = 5, env = "'()") : String
  w(<<-SCM)
    (define c (mcp-connect "#{SERVER}" '() 'timeout #{timeout} 'env #{env}))
    (define (failure thunk) (guard (e ((mcp-error? e) (list 'mcp-error (error-object-message e)))) (thunk)))
    (define result #{body})
    (mcp-close c)
    result
    SCM
end

describe "(creme mcp-client)" do
  it "initializes, lists the tools and calls them, skipping notifications" do
    with_client(%((map (lambda (t) (ref t 'name)) (mcp-tools c)))).should eq(%(("echo" "boom")))
    with_client(%((mcp-call c "echo" '()))).should eq(%(((n . 1))))
  end

  it "gives JSON text as data, other text as text, and unwraps {result: json-text}" do
    with_client(%((mcp-call c "plain" '((q . "x"))))).should eq(%("hello"))
    with_client(%((mcp-call c "wrapped" '()))).should eq(%((1 2)))
  end

  it "raises mcp errors for a tool error, an error answer, a timeout and a server that exits" do
    with_client(%((failure (lambda () (mcp-call c "boom" '()))))).should eq(%((mcp-error "boom: no such issue")))
    with_client(%((failure (lambda () (mcp-call c "bad" '()))))).should eq(%((mcp-error "tools/call: unknown tool")))
    with_client(%((failure (lambda () (mcp-call c "slow" '())))), timeout: 1).should eq(%((mcp-error "tools/call: timed out after 1s")))
    with_client(%((failure (lambda () (mcp-call c "quit" '()))))).should eq(%((mcp-error "tools/call: server exited")))
  end

  it "sends an empty object, not an empty list, for no capabilities, no params and no arguments" do
    # The fake server, like the MCP SDK, rejects [] in place of {}: initialize and these calls would fail.
    with_client(%((list (length (mcp-tools c)) (mcp-call c "echo" '())))).should eq(%((2 ((n . 1)))))
  end

  it "kills a server that ignores SIGTERM when closing" do
    started = Time.instant
    with_client(%((mcp-call c "plain" '())), env: %('(("FAKE_MCP_IGNORE_TERM" . "1")))).should eq(%("hello"))
    # 5 seconds of grace before SIGKILL, and room for a slow CI runner.
    (Time.instant - started).should be < 20.seconds
  end

  it "says when the server cannot be started" do
    w(%((guard (e ((mcp-error? e) (error-object-message e))) (mcp-connect "/nonexistent/mcp" '())))).should eq(%("MCP server not found: /nonexistent/mcp"))
  end
end
