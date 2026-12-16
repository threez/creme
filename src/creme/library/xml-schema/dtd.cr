# (creme xml-schema dtd), generated from modules/creme/xml-schema/dtd.sld by `make libs`:
# do not edit. `require "creme/library/xml-schema/dtd"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../extra"
require "../hash-table"
require "../regex"
require "../scanner"
require "../scheme/base"
require "../scheme/char"
require "../scheme/cxr"
require "../string"
require "../xml-schema"

Creme::Embedded.add "creme/xml-schema/dtd.sld", {{ read_file("#{__DIR__}/../../../../modules/creme/xml-schema/dtd.sld") }}
