# (creme surf), generated from modules/creme/surf.sld by `make libs`:
# do not edit. `require "creme/library/surf"` compiles it into a
# program, with every library it imports.
require "../core"
require "./html"
require "./json-builder"
require "./mux"
require "./scheme/base"
require "./scheme/write"
require "./string"
require "./time"

Creme::Embedded.add "creme/surf.sld", {{ read_file("#{__DIR__}/../../../modules/creme/surf.sld") }}
