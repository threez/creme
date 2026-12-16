# (creme disassemble), generated from modules/creme/disassemble.sld by `make libs`:
# do not edit. `require "creme/library/disassemble"` compiles it into a
# program, with every library it imports.
require "../core"
require "./bytecode"
require "./extra"
require "./scheme/base"
require "./scheme/write"

Creme::Embedded.add "creme/disassemble.sld", {{ read_file("#{__DIR__}/../../../modules/creme/disassemble.sld") }}
