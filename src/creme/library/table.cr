# (creme table), generated from modules/creme/table.sld by `make libs`:
# do not edit. `require "creme/library/table"` compiles it into a
# program, with every library it imports.
require "../core"
require "./extra"
require "./scheme/base"
require "./scheme/cxr"
require "./scheme/write"
require "./string"

Creme::Embedded.add "creme/table.sld", {{ read_file("#{__DIR__}/../../../modules/creme/table.sld") }}
