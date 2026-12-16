# (creme hardware), generated from modules/creme/hardware.sld by `make libs`:
# do not edit. `require "creme/library/hardware"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/hardware"

Creme::Embedded.add "creme/hardware.sld", {{ read_file("#{__DIR__}/../../../modules/creme/hardware.sld") }}
