# (creme ipaddr), generated from modules/creme/ipaddr.sld by `make libs`:
# do not edit. `require "creme/library/ipaddr"` compiles it into a
# program, with every library it imports.
require "../core"
require "./scheme/base"
require "./string"

Creme::Embedded.add "creme/ipaddr.sld", {{ read_file("#{__DIR__}/../../../modules/creme/ipaddr.sld") }}
