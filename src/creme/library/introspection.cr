# (creme introspection), generated from modules/creme/introspection.sld by `make libs`:
# do not edit. `require "creme/library/introspection"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/introspection"

Creme::Embedded.add "creme/introspection.sld", {{ read_file("#{__DIR__}/../../../modules/creme/introspection.sld") }}
