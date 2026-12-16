# (creme scheme-lexer), generated from modules/creme/scheme-lexer.sld by `make libs`:
# do not edit. `require "creme/library/scheme-lexer"` compiles it into a
# program, with every library it imports.
require "../core"
require "./regex"
require "./scheme/base"
require "./scheme/char"

Creme::Embedded.add "creme/scheme-lexer.sld", {{ read_file("#{__DIR__}/../../../modules/creme/scheme-lexer.sld") }}
