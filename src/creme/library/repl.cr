# (creme repl), generated from modules/creme/repl.sld by `make libs`:
# do not edit. `require "creme/library/repl"` compiles it into a
# program, with every library it imports.
require "../core"
require "./extra"
require "./highlight"
require "./introspection"
require "./scheme-lexer"
require "./scheme/base"
require "./scheme/char"
require "./scheme/cxr"
require "./scheme/eval"
require "./scheme/read"
require "./scheme/repl"
require "./scheme/write"
require "./string"
require "./term"
require "./version"

Creme::Embedded.add "creme/repl.sld", {{ read_file("#{__DIR__}/../../../modules/creme/repl.sld") }}
