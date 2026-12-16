# (creme json-builder), generated from modules/creme/json-builder.sld by `make libs`:
# do not edit. `require "creme/library/json-builder"` compiles it into a
# program, with every library it imports.
require "../core"
require "./scheme/base"
require "./scheme/write"
require "./string"

Creme::Embedded.add "creme/json-builder.sld", {{ read_file("#{__DIR__}/../../../modules/creme/json-builder.sld") }}
