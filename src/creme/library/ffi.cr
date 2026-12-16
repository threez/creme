# (creme ffi), generated from modules/creme/ffi.sld by `make libs`:
# do not edit. `require "creme/library/ffi"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/ffi"

Creme::Embedded.add "creme/ffi.sld", {{ read_file("#{__DIR__}/../../../modules/creme/ffi.sld") }}
