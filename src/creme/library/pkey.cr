# (creme pkey), generated from modules/creme/pkey.sld by `make libs`:
# do not edit. `require "creme/library/pkey"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/pkey"

Creme::Embedded.add "creme/pkey.sld", {{ read_file("#{__DIR__}/../../../modules/creme/pkey.sld") }}
