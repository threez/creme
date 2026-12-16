# (creme numfmt), generated from modules/creme/numfmt.sld by `make libs`:
# do not edit. `require "creme/library/numfmt"` compiles it into a
# program, with every library it imports.
require "../core"
require "./scheme/base"

Creme::Embedded.add "creme/numfmt.sld", {{ read_file("#{__DIR__}/../../../modules/creme/numfmt.sld") }}
