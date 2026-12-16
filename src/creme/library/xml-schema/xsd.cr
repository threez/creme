# (creme xml-schema xsd), generated from modules/creme/xml-schema/xsd.sld by `make libs`:
# do not edit. `require "creme/library/xml-schema/xsd"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../extra"
require "../file"
require "../hash-table"
require "../scheme/base"
require "../scheme/char"
require "../scheme/cxr"
require "../string"
require "../xml"
require "../xml-schema"

Creme::Embedded.add "creme/xml-schema/xsd.sld", {{ read_file("#{__DIR__}/../../../../modules/creme/xml-schema/xsd.sld") }}
