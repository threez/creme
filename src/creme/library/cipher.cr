# (creme cipher), generated from modules/creme/cipher.sld by `make libs`:
# do not edit. `require "creme/library/cipher"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/cipher"

Creme::Embedded.add "creme/cipher.sld", {{ read_file("#{__DIR__}/../../../modules/creme/cipher.sld") }}
