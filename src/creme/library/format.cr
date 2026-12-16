# (creme format), generated from modules/creme/format.sld by `make libs`:
# do not edit. `require "creme/library/format"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/format"

Creme::Embedded.add "creme/format.sld", {{ read_file("#{__DIR__}/../../../modules/creme/format.sld") }}
