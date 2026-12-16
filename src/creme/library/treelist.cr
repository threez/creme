# (creme treelist), generated from modules/creme/treelist.sld by `make libs`:
# do not edit. `require "creme/library/treelist"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/treelist"

Creme::Embedded.add "creme/treelist.sld", {{ read_file("#{__DIR__}/../../../modules/creme/treelist.sld") }}
