# (creme pstore), generated from modules/creme/pstore.sld by `make libs`:
# do not edit. `require "creme/library/pstore"` compiles it into a
# program, with every library it imports.
require "../core"
require "./file"
require "./hash-table"
require "./scheme/base"
require "./scheme/read"
require "./scheme/write"

Creme::Embedded.add "creme/pstore.sld", {{ read_file("#{__DIR__}/../../../modules/creme/pstore.sld") }}
