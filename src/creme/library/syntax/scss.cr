# (creme syntax scss), generated from modules/creme/syntax/scss.sld by `make libs`:
# do not edit. `require "creme/library/syntax/scss"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../css"
require "../extra"
require "../peg"
require "../scanner"
require "../scheme/base"
require "../scheme/char"
require "../string"

Creme::Embedded.add "creme/syntax/scss.sld", {{ read_file("#{__DIR__}/../../../../modules/creme/syntax/scss.sld") }}
