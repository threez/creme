# (creme peg), generated from modules/creme/peg.sld by `make libs`:
# do not edit. `require "creme/library/peg"` compiles it into a
# program, with every library it imports.
require "../core"
require "./scheme/base"

Creme::Embedded.add "creme/peg.sld", {{ read_file("#{__DIR__}/../../../modules/creme/peg.sld") }}
