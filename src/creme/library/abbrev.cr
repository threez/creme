# (creme abbrev), generated from modules/creme/abbrev.sld by `make libs`:
# do not edit. `require "creme/library/abbrev"` compiles it into a
# program, with every library it imports.
require "../core"
require "./hash-table"
require "./scheme/base"

Creme::Embedded.add "creme/abbrev.sld", {{ read_file("#{__DIR__}/../../../modules/creme/abbrev.sld") }}
