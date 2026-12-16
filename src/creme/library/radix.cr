# (creme radix), generated from modules/creme/radix.sld by `make libs`:
# do not edit. `require "creme/library/radix"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/radix"

Creme::Embedded.add "creme/radix.sld", {{ read_file("#{__DIR__}/../../../modules/creme/radix.sld") }}
