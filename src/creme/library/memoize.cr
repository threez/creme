# (creme memoize), generated from modules/creme/memoize.sld by `make libs`:
# do not edit. `require "creme/library/memoize"` compiles it into a
# program, with every library it imports.
require "../core"
require "./hash-table"
require "./scheme/base"

Creme::Embedded.add "creme/memoize.sld", {{ read_file("#{__DIR__}/../../../modules/creme/memoize.sld") }}
