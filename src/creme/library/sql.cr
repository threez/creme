# (creme sql), generated from modules/creme/sql.sld by `make libs`:
# do not edit. `require "creme/library/sql"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/sql"
require "./scheme/base"

Creme::Embedded.add "creme/sql.sld", {{ read_file("#{__DIR__}/../../../modules/creme/sql.sld") }}
