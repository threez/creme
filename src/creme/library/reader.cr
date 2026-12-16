# (creme reader), generated from modules/creme/reader.sld by `make libs`:
# do not edit. `require "creme/library/reader"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/reader"

Creme::Embedded.add "creme/reader.sld", {{ read_file("#{__DIR__}/../../../modules/creme/reader.sld") }}
