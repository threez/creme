# (creme extra), generated from modules/creme/extra.sld by `make libs`:
# do not edit. `require "creme/library/extra"` compiles it into a
# program, with every library it imports.
require "../core"
require "./scheme/base"
require "./scheme/write"

Creme::Embedded.add "creme/extra.sld", {{ read_file("#{__DIR__}/../../../modules/creme/extra.sld") }}
