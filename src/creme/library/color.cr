# (creme color), generated from modules/creme/color.sld by `make libs`:
# do not edit. `require "creme/library/color"` compiles it into a
# program, with every library it imports.
require "../core"
require "./numfmt"
require "./scheme/base"
require "./scheme/cxr"

Creme::Embedded.add "creme/color.sld", {{ read_file("#{__DIR__}/../../../modules/creme/color.sld") }}
