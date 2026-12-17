# (creme github gh), generated from modules/creme/github/gh.sld by `make libs`:
# do not edit. `require "creme/library/github/gh"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../command"
require "../data"
require "../extra"
require "../scheme/base"
require "../scheme/char"
require "../scheme/file"
require "../scheme/process-context"
require "../string"

Creme::Embedded.add "creme/github/gh.sld", {{ read_file("#{__DIR__}/../../../../modules/creme/github/gh.sld") }}
