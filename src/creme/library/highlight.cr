# (creme highlight), generated from modules/creme/highlight.sld by `make libs`:
# do not edit. `require "creme/library/highlight"` compiles it into a
# program, with every library it imports.
require "../core"
require "./scheme-lexer"
require "./scheme/base"

Creme::Embedded.add "creme/highlight.sld", {{ read_file("#{__DIR__}/../../../modules/creme/highlight.sld") }}
