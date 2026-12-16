# (dialect ruby), generated from modules/dialect/ruby.sld by `make libs`:
# do not edit. `require "creme/library/dialect/ruby"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../hash-table"
require "../scheme/base"
require "../scheme/char"
require "../scheme/write"
require "../sort"
require "../string"

Creme::Embedded.add "dialect/ruby.sld", {{ read_file("#{__DIR__}/../../../../modules/dialect/ruby.sld") }}
