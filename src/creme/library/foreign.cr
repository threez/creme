# (creme foreign), generated from modules/creme/foreign.sld by `make libs`:
# do not edit. `require "creme/library/foreign"` compiles it into a
# program, with every library it imports.
require "../core"
require "./ffi"
require "./scheme/base"

Creme::Embedded.add "creme/foreign.sld", {{ read_file("#{__DIR__}/../../../modules/creme/foreign.sld") }}
