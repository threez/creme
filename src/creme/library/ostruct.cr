# (creme ostruct), generated from modules/creme/ostruct.sld by `make libs`:
# do not edit. `require "creme/library/ostruct"` compiles it into a
# program, with every library it imports.
require "../core"
require "./hash-table"
require "./scheme/base"

Creme::Embedded.add "creme/ostruct.sld", {{ read_file("#{__DIR__}/../../../modules/creme/ostruct.sld") }}
