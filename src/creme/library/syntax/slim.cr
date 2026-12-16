# (creme syntax slim), generated from modules/creme/syntax/slim.sld by `make libs`:
# do not edit. `require "creme/library/syntax/slim"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../extra"
require "../html"
require "../peg"
require "../scanner"
require "../scheme/base"
require "../scheme/char"
require "../scheme/cxr"
require "../scheme/eval"
require "../scheme/read"
require "../string"

Creme::Embedded.add "creme/syntax/slim.sld", {{ read_file("#{__DIR__}/../../../../modules/creme/syntax/slim.sld") }}
