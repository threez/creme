# (creme matrix), generated from modules/creme/matrix.sld by `make libs`:
# do not edit. `require "creme/library/matrix"` compiles it into a
# program, with every library it imports.
require "../core"
require "./scheme/base"

Creme::Embedded.add "creme/matrix.sld", {{ read_file("#{__DIR__}/../../../modules/creme/matrix.sld") }}
