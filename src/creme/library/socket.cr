# (creme socket), generated from modules/creme/socket.sld by `make libs`:
# do not edit. `require "creme/library/socket"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/socket"
require "./extra"
require "./scheme/base"

Creme::Embedded.add "creme/socket.sld", {{ read_file("#{__DIR__}/../../../modules/creme/socket.sld") }}
