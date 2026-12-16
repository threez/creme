# (creme json-file), generated from modules/creme/json-file.sld by `make libs`:
# do not edit. `require "creme/library/json-file"` compiles it into a
# program, with every library it imports.
require "../core"
require "./data"
require "./file"
require "./path"
require "./scheme/base"

Creme::Embedded.add "creme/json-file.sld", {{ read_file("#{__DIR__}/../../../modules/creme/json-file.sld") }}
