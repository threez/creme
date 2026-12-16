# (creme shell), generated from modules/creme/shell.sld by `make libs`:
# do not edit. `require "creme/library/shell"` compiles it into a
# program, with every library it imports.
require "../core"
require "./process"
require "./scheme/base"
require "./scheme/cxr"

Creme::Embedded.add "creme/shell.sld", {{ read_file("#{__DIR__}/../../../modules/creme/shell.sld") }}
