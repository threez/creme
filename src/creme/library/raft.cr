# (creme raft), generated from modules/creme/raft.sld by `make libs`:
# do not edit. `require "creme/library/raft"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/raft"

Creme::Embedded.add "creme/raft.sld", {{ read_file("#{__DIR__}/../../../modules/creme/raft.sld") }}
