# (creme hash-table), generated from modules/creme/hash-table.sld by `make libs`:
# do not edit. `require "creme/library/hash-table"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/hash_table"

Creme::Embedded.add "creme/hash-table.sld", {{ read_file("#{__DIR__}/../../../modules/creme/hash-table.sld") }}
