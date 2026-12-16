# (creme data), generated from modules/creme/data.sld by `make libs`:
# do not edit. `require "creme/library/data"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/json"
require "./scheme/base"
require "./scheme/char"

Creme::Embedded.add "creme/data.sld", {{ read_file("#{__DIR__}/../../../modules/creme/data.sld") }}
