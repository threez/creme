# (creme scanner), generated from modules/creme/scanner.sld by `make libs`:
# do not edit. `require "creme/library/scanner"` compiles it into a
# program, with every library it imports.
require "../core"
require "./scheme/base"
require "./scheme/char"

Creme::Embedded.add "creme/scanner.sld", {{ read_file("#{__DIR__}/../../../modules/creme/scanner.sld") }}
