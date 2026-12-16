# (creme term), generated from modules/creme/term.sld by `make libs`:
# do not edit. `require "creme/library/term"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/term"

Creme::Embedded.add "creme/term.sld", {{ read_file("#{__DIR__}/../../../modules/creme/term.sld") }}
