# (creme atlassian jira), generated from modules/creme/atlassian/jira.sld by `make libs`:
# do not edit. `require "creme/library/atlassian/jira"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../data"
require "../extra"
require "../http"
require "../mime"
require "../regex"
require "../scheme/base"
require "../scheme/char"
require "../scheme/cxr"
require "../scheme/inexact"
require "../string"
require "../time"
require "../uri"

Creme::Embedded.add "creme/atlassian/jira.sld", {{ read_file("#{__DIR__}/../../../../modules/creme/atlassian/jira.sld") }}
