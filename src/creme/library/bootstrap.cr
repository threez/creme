# (creme bootstrap), generated from modules/creme/bootstrap.sld by `make libs`:
# do not edit. `require "creme/library/bootstrap"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/bootstrap"

Creme::Embedded.add "creme/bootstrap.sld", {{ read_file("#{__DIR__}/../../../modules/creme/bootstrap.sld") }}
