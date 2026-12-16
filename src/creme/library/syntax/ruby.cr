# (creme syntax ruby), generated from modules/creme/syntax/ruby.sld by `make libs`:
# do not edit. `require "creme/library/syntax/ruby"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../dialect/ruby"
require "../hash-table"
require "../lr"
require "../scheme/base"
require "../scheme/char"
require "../scheme/cxr"
require "../scheme/write"

Creme::Embedded.add "creme/syntax/ruby.sld", {{ read_file("#{__DIR__}/../../../../modules/creme/syntax/ruby.sld") }}
