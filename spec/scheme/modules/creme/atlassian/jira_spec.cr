require "http/server"
require "json"
require "../../../../spec_helper"

# A Jira stand-in on a free port: each request goes into JIRA_SEEN ("METHOD path?query body"), and the path picks
# the answer.
private JIRA_SEEN = [] of String

# ameba:disable Metrics/CyclomaticComplexity
private def jira_answer(context : HTTP::Server::Context) : Nil
  req = context.request
  body = req.body.try(&.gets_to_end) || ""
  JIRA_SEEN << "#{req.method} #{req.resource}#{body.empty? ? "" : " " + body}"
  res = context.response
  res.content_type = "application/json"
  res.headers["Date"] = "Thu, 01 Jan 2099 00:00:00 GMT"
  auth = req.headers["Authorization"]?
  return (res.status_code = 401; res.print(%({"errorMessages":["You are not logged in"]}))) unless auth == "Bearer tok"
  case {req.method, req.path}
  when {"GET", "/rest/api/2/myself"} then res.print(%({"name":"me","displayName":"Me"}))
  when {"GET", "/rest/api/2/search"}
    start = req.query_params["startAt"]
    res.print(start == "0" ? %({"issues":[{"key":"A-1"},{"key":"A-2"}],"total":3}) : %({"issues":[{"key":"A-3"}],"total":3}))
  when {"GET", "/rest/api/2/issue/A-1"} then res.print(%({"key":"A-1","fields":{"comment":{"comments":[{"id":"10"}],"total":2}}}))
  when {"GET", "/rest/api/2/issue/A-404"}
    res.status_code = 404
    res.print(%({"errorMessages":["Issue Does Not Exist"],"errors":{}}))
  when {"GET", "/rest/api/2/issue/A-1/comment"} then res.print(%({"comments":[{"id":"11"}],"total":2,"startAt":1}))
  when {"POST", "/rest/api/2/issue/A-1/comment"}
    res.status_code = 201
    res.print(%({"id":"12","body":"hi"}))
  when {"POST", "/rest/api/2/issue/A-504/comment"} then res.status_code = 504
  when {"POST", "/rest/api/2/issue/A-400/comment"}
    res.status_code = 400
    res.print(%({"errorMessages":[],"errors":{"comment":"Comment body can not be empty!"}}))
  when {"GET", "/rest/api/2/issue/A-1/transitions"}
    res.print(%({"transitions":[{"id":"5","name":"Start","to":{"name":"In Progress"}},{"id":"7","name":"Close","to":{"name":"Done"}}]}))
  when {"POST", "/rest/api/2/issue/A-1/transitions"} then res.status_code = 204
  when {"GET", "/rest/api/2/rate"}
    res.status_code = 429
    res.headers["Retry-After"] = "2"
  when {"GET", "/rest/api/2/moved"}
    res.status_code = 302
    res.headers["Location"] = "https://elsewhere/"
  when {"GET", "/rest/api/2/html"} then res.print("<html>down</html>")
  when {"GET", "/rest/api/2/nulls"}
    res.status_code = 400
    res.print(%({"errorMessages":[null,"bad"],"errors":{"f":null}}))
  when {"GET", "/rest/api/2/user/viewissue/search"} then res.print(%([{"name":"anna","emailAddress":"anna@x.de"}]))
  when {"GET", "/rest/internal/2/reactions/emojis"}
    res.print(%({"emojis":[{"id":"1F525","order":2},{"id":"1f44d","order":1},{"id":"zz"}]}))
  when {"POST", "/rest/internal/2/reactions/view"}                                      then res.print(%([{"commentId":11,"emojiId":"1f44d","count":1}]))
  when {"POST", "/rest/internal/2/reactions"}, {"DELETE", "/rest/internal/2/reactions"} then res.status_code = 204
  else
    res.status_code = 500
  end
end

private JIRA_SERVER = HTTP::Server.new { |context| jira_answer(context) }
private JIRA_PORT   = JIRA_SERVER.bind_tcp("127.0.0.1", 0).port
spawn { JIRA_SERVER.listen }

private def jw(src : String) : String
  interp = Creme::Interpreter.new(library_search_path: ["./modules"])
  Creme.run_source(interp, <<-SCM).write_string
    (import (scheme base) (scheme cxr) (creme data) (creme atlassian jira))
    (define j (make-jira "http://127.0.0.1:#{JIRA_PORT}/" "tok" 'timeout 5))
    (define (kind thunk)
      (guard (e ((jira-error? e) (list (jira-error-kind e) (jira-error-status e) (jira-error-retry-after e) (error-object-message e))))
        (thunk)))
    #{src}
    SCM
end

describe "(creme atlassian jira)" do
  it "searches page by page and reads issues and their comments" do
    JIRA_SEEN.clear
    jw(<<-SCM).should eq(%((("A-1" "A-2" "A-3") ("10" "11") "me" #t)))
      (list (map (lambda (i) (ref i 'key)) (jira-search-all j "project = A AND text ~ \\"x y\\"" 'page 2 'fields "key"))
            (map (lambda (c) (ref c 'id)) (jira-issue-comments j (jira-issue j "A-1" 'changelog #t)))
            (ref (jira-myself j) 'name)
            (> (jira-clock-offset j) 0))
      SCM
    JIRA_SEEN.first(4).should eq([
      "GET /rest/api/2/search?jql=project+%3D+A+AND+text+~+%22x+y%22&startAt=0&maxResults=2&fields=key",
      "GET /rest/api/2/search?jql=project+%3D+A+AND+text+~+%22x+y%22&startAt=2&maxResults=2&fields=key",
      "GET /rest/api/2/issue/A-1?expand=changelog",
      "GET /rest/api/2/issue/A-1/comment?startAt=1&maxResults=100",
    ])
  end

  it "comments, finds transitions by name or target status, and moves issues" do
    JIRA_SEEN.clear
    jw(<<-SCM).should eq(%(("1" "12" "5" "7" #f #f)))
      (list (ref (jira-pick-transition '(((id . "1") (name . "Go") (to . ((name . "Gone"))))) "gone") 'id)
            (ref (jira-add-comment j "A-1" "hi [~anna]") 'id)
            (ref (jira-transition-for j "A-1" "start") 'id)
            (ref (jira-transition-for j "A-1" "DONE") 'id)
            (jira-transition-for j "A-1" "Reopen")
            (jira-transition! j "A-1" 7))
      SCM
    JIRA_SEEN.should contain(%(POST /rest/api/2/issue/A-1/comment {"body":"hi [~anna]"}))
    JIRA_SEEN.last.should eq(%(POST /rest/api/2/issue/A-1/transitions {"transition":{"id":"7"}}))
  end

  it "names each failure" do
    jw(<<-SCM).should eq(%(((not-found 404 #f "GET /rest/api/2/issue/A-404: HTTP 404 (Issue Does Not Exist)") (rate-limited 429 5 "GET /rest/api/2/rate: HTTP 429") (redirect 302 #f "GET /rest/api/2/moved: Jira redirects (HTTP 302); is the URL its base URL?") (parse 200 #f "GET /rest/api/2/html: the answer is not JSON") (unknown-outcome 504 #f "POST /rest/api/2/issue/A-504/comment: HTTP 504") (invalid 400 #f "POST /rest/api/2/issue/A-400/comment: HTTP 400 (comment: Comment body can not be empty!)") (auth 401 #f "GET /rest/api/2/myself: HTTP 401 (You are not logged in)") (unreachable #f #f) (invalid 400 #f "GET /rest/api/2/nulls: HTTP 400 (null; bad; f: null)"))))
      (list (kind (lambda () (jira-issue j "A-404")))
            (kind (lambda () (jira-request j "GET" "/rest/api/2/rate")))
            (kind (lambda () (jira-request j "GET" "/rest/api/2/moved")))
            (kind (lambda () (jira-request j "GET" "/rest/api/2/html")))
            (kind (lambda () (jira-add-comment j "A-504" "x")))
            (kind (lambda () (jira-add-comment j "A-400" "")))
            (kind (lambda () (jira-myself (make-jira "http://127.0.0.1:#{JIRA_PORT}" "wrong"))))
            (let ((k (kind (lambda () (jira-myself (make-jira "http://127.0.0.1:1" "tok" 'timeout 2))))))
              (list (car k) (cadr k) (caddr k)))
            (kind (lambda () (jira-request j "GET" "/rest/api/2/nulls"))))
      SCM
  end

  it "reads and gives comment reactions, mentions and emoji" do
    JIRA_SEEN.clear
    jw(<<-SCM).should eq(%((("1f44d" "1f525") (((commentId . 11) (emojiId . "1f44d") (count . 1))) #f #f "anna" "👍" "1f44d" ":smile:" (((name . "anna") (account? . #f)) ((name . "x-1") (account? . #t))) "[~anna]" #t #f "http://127.0.0.1:#{JIRA_PORT}/browse/A-1")))
      (list (jira-reaction-emojis j)
            (jira-comment-reactions j '("11" "12"))
            (jira-react j "11" "1f44d")
            (jira-unreact j "11" "1f44d")
            (ref (car (jira-issue-users j "A-1" "an" 'exact #t)) 'name)
            (jira-emoji "1f44d") (jira-emoji-id "👍") (jira-emoji "smile")
            (jira-mentions "hi [~anna] and [~ACCOUNTID:x-1], again [~Anna]")
            (jira-mention "anna") (jira-issue-key? "AB_2-12") (jira-issue-key? "ab-1")
            (jira-browse-url j "A-1"))
      SCM
    JIRA_SEEN.should contain(%(POST /rest/internal/2/reactions/view {"commentIds":[11,12]}))
    JIRA_SEEN.should contain(%(DELETE /rest/internal/2/reactions?commentId=11&emojiId=1f44d))
  end
end
