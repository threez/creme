# (creme file), generated from modules/creme/file.sld by `make libs`:
# do not edit. `require "creme/library/file"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/file"

Creme::Embedded.add "creme/file.sld", {{ read_file("#{__DIR__}/../../../modules/creme/file.sld") }}
