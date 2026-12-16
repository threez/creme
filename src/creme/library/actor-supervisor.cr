# (creme actor-supervisor), generated from modules/creme/actor-supervisor.sld by `make libs`:
# do not edit. `require "creme/library/actor-supervisor"` compiles it into a
# program, with every library it imports.
require "../core"
require "./actor"
require "./extra"
require "./match"
require "./scheme/base"
require "./scheme/cxr"

Creme::Embedded.add "creme/actor-supervisor.sld", {{ read_file("#{__DIR__}/../../../modules/creme/actor-supervisor.sld") }}
