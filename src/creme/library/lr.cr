# (creme lr), generated from modules/creme/lr.sld by `make libs`:
# do not edit. `require "creme/library/lr"` compiles it into a
# program, with every library it imports.
require "../core"
require "./extra"
require "./hash-table"
require "./scheme/base"
require "./scheme/cxr"
require "./sort"

Creme::Embedded.add "creme/lr.sld", {{ read_file("#{__DIR__}/../../../modules/creme/lr.sld") }}
