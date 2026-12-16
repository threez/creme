# (creme jose), generated from modules/creme/jose.sld by `make libs`:
# do not edit. `require "creme/library/jose"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/jose"

Creme::Embedded.add "creme/jose.sld", {{ read_file("#{__DIR__}/../../../modules/creme/jose.sld") }}
