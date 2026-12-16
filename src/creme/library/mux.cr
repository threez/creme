# (creme mux), generated from modules/creme/mux.sld by `make libs`:
# do not edit. `require "creme/library/mux"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/mux"

Creme::Embedded.add "creme/mux.sld", {{ read_file("#{__DIR__}/../../../modules/creme/mux.sld") }}
