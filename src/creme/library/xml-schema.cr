# (creme xml-schema), generated from modules/creme/xml-schema.sld by `make libs`:
# do not edit. `require "creme/library/xml-schema"` compiles it into a
# program, with every library it imports.
require "../core"
require "./extra"
require "./hash-table"
require "./regex"
require "./scheme/base"
require "./scheme/char"
require "./scheme/cxr"
require "./scheme/write"
require "./string"

Creme::Embedded.add "creme/xml-schema.sld", {{ read_file("#{__DIR__}/../../../modules/creme/xml-schema.sld") }}
