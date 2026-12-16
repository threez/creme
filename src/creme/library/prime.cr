# (creme prime), generated from modules/creme/prime.sld by `make libs`:
# do not edit. `require "creme/library/prime"` compiles it into a
# program, with every library it imports.
require "../core"
require "./scheme/base"

Creme::Embedded.add "creme/prime.sld", {{ read_file("#{__DIR__}/../../../modules/creme/prime.sld") }}
