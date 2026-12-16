# (creme raft-machine), generated from modules/creme/raft-machine.sld by `make libs`:
# do not edit. `require "creme/library/raft-machine"` compiles it into a
# program, with every library it imports.
require "../core"
require "./raft"
require "./scheme/base"
require "./scheme/read"
require "./scheme/write"

Creme::Embedded.add "creme/raft-machine.sld", {{ read_file("#{__DIR__}/../../../modules/creme/raft-machine.sld") }}
