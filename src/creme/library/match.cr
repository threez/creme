# (creme match), generated from modules/creme/match.sld by `make libs`:
# do not edit. `require "creme/library/match"` compiles it into a
# program, with every library it imports.
require "../core"
require "./introspection"
require "./scheme/base"

Creme::Embedded.add "creme/match.sld", {{ read_file("#{__DIR__}/../../../modules/creme/match.sld") }}
