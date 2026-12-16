# (creme prof), generated from modules/creme/prof.sld by `make libs`:
# do not edit. `require "creme/library/prof"` compiles it into a
# program, with every library it imports.
require "../core"
require "./prof-native"
require "./prof-vm"

Creme::Embedded.add "creme/prof.sld", {{ read_file("#{__DIR__}/../../../modules/creme/prof.sld") }}
