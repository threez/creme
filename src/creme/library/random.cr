# (creme random), generated from modules/creme/random.sld by `make libs`:
# do not edit. `require "creme/library/random"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/random"

Creme::Embedded.add "creme/random.sld", {{ read_file("#{__DIR__}/../../../modules/creme/random.sld") }}
