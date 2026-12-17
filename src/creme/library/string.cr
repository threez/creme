# (creme string), generated from modules/creme/string.sld by `make libs`:
# do not edit. `require "creme/library/string"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/string"
require "./scheme/base"
require "./scheme/char"
require "./scheme/cxr"

Creme::Embedded.add "creme/string.sld", {{ read_file("#{__DIR__}/../../../modules/creme/string.sld") }}
