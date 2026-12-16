# (creme for), generated from modules/creme/for.sld by `make libs`:
# do not edit. `require "creme/library/for"` compiles it into a
# program, with every library it imports.
require "../core"
require "./scheme/base"

Creme::Embedded.add "creme/for.sld", {{ read_file("#{__DIR__}/../../../modules/creme/for.sld") }}
