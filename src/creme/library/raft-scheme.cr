# (creme raft-scheme), generated from modules/creme/raft-scheme.sld by `make libs`:
# do not edit. `require "creme/library/raft-scheme"` compiles it into a
# program, with every library it imports.
require "../core"
require "./actor"
require "./hash-table"
require "./process"
require "./random"
require "./scheme/base"
require "./scheme/char"
require "./scheme/write"
require "./sql"

Creme::Embedded.add "creme/raft-scheme.sld", {{ read_file("#{__DIR__}/../../../modules/creme/raft-scheme.sld") }}
Creme::Embedded.add "creme/raft-scheme/core.scm", {{ read_file("#{__DIR__}/../../../modules/creme/raft-scheme/core.scm") }}
