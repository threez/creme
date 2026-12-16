# (creme pathname), generated from modules/creme/pathname.sld by `make libs`:
# do not edit. `require "creme/library/pathname"` compiles it into a
# program, with every library it imports.
require "../core"
require "./scheme/base"
require "./string"

Creme::Embedded.add "creme/pathname.sld", {{ read_file("#{__DIR__}/../../../modules/creme/pathname.sld") }}
