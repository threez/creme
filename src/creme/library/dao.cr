# (creme dao), generated from modules/creme/dao.sld by `make libs`:
# do not edit. `require "creme/library/dao"` compiles it into a
# program, with every library it imports.
require "../core"
require "./hash-table"
require "./scheme/base"
require "./scheme/write"
require "./sql"
require "./sxql"

Creme::Embedded.add "creme/dao.sld", {{ read_file("#{__DIR__}/../../../modules/creme/dao.sld") }}
