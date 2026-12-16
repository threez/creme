# (creme tsort), generated from modules/creme/tsort.sld by `make libs`:
# do not edit. `require "creme/library/tsort"` compiles it into a
# program, with every library it imports.
require "../core"
require "./extra"
require "./hash-table"
require "./scheme/base"

Creme::Embedded.add "creme/tsort.sld", {{ read_file("#{__DIR__}/../../../modules/creme/tsort.sld") }}
