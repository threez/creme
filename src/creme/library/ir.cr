# (creme ir), generated from modules/creme/ir.sld by `make libs`:
# do not edit. `require "creme/library/ir"` compiles it into a
# program, with every library it imports.
require "../core"
require "./extra"
require "./introspection"
require "./scheme/base"

Creme::Embedded.add "creme/ir.sld", {{ read_file("#{__DIR__}/../../../modules/creme/ir.sld") }}
