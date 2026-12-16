# (creme actor), generated from modules/creme/actor.sld by `make libs`:
# do not edit. `require "creme/library/actor"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/actor"

Creme::Embedded.add "creme/actor.sld", {{ read_file("#{__DIR__}/../../../modules/creme/actor.sld") }}
