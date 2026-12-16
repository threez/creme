# (creme escm), generated from modules/creme/escm.sld by `make libs`:
# do not edit. `require "creme/library/escm"` compiles it into a
# program, with every library it imports.
require "../core"
require "./scanner"
require "./scheme/base"
require "./scheme/eval"
require "./scheme/read"
require "./scheme/write"

Creme::Embedded.add "creme/escm.sld", {{ read_file("#{__DIR__}/../../../modules/creme/escm.sld") }}
