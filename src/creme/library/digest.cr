# (creme digest), generated from modules/creme/digest.sld by `make libs`:
# do not edit. `require "creme/library/digest"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/digest"

Creme::Embedded.add "creme/digest.sld", {{ read_file("#{__DIR__}/../../../modules/creme/digest.sld") }}
