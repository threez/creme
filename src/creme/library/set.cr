# (creme set), generated from modules/creme/set.sld by `make libs`:
# do not edit. `require "creme/library/set"` compiles it into a
# program, with every library it imports.
require "../core"
require "./hash-table"
require "./scheme/base"
require "./sort"

Creme::Embedded.add "creme/set.sld", {{ read_file("#{__DIR__}/../../../modules/creme/set.sld") }}
