# (creme tui), generated from modules/creme/tui.sld by `make libs`:
# do not edit. `require "creme/library/tui"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/tui"

Creme::Embedded.add "creme/tui.sld", {{ read_file("#{__DIR__}/../../../modules/creme/tui.sld") }}
