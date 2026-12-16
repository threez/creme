# (creme pipe), generated from modules/creme/pipe.sld by `make libs`:
# do not edit. `require "creme/library/pipe"` compiles it into a
# program, with every library it imports.
require "../core"
require "./scheme/base"

Creme::Embedded.add "creme/pipe.sld", {{ read_file("#{__DIR__}/../../../modules/creme/pipe.sld") }}
