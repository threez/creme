# (creme css), generated from modules/creme/css.sld by `make libs`:
# do not edit. `require "creme/library/css"` compiles it into a
# program, with every library it imports.
require "../core"
require "./extra"
require "./scheme/base"
require "./scheme/write"
require "./string"

Creme::Embedded.add "creme/css.sld", {{ read_file("#{__DIR__}/../../../modules/creme/css.sld") }}
