# (creme svg), generated from modules/creme/svg.sld by `make libs`:
# do not edit. `require "creme/library/svg"` compiles it into a
# program, with every library it imports.
require "../core"
require "./color"
require "./html"
require "./numfmt"
require "./scheme/base"

Creme::Embedded.add "creme/svg.sld", {{ read_file("#{__DIR__}/../../../modules/creme/svg.sld") }}
