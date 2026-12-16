# (creme prof-vm), generated from modules/creme/prof-vm.sld by `make libs`:
# do not edit. `require "creme/library/prof-vm"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/prof_vm"

Creme::Embedded.add "creme/prof-vm.sld", {{ read_file("#{__DIR__}/../../../modules/creme/prof-vm.sld") }}
