# (creme sxql), generated from modules/creme/sxql.sld by `make libs`:
# do not edit. `require "creme/library/sxql"` compiles it into a
# program, with every library it imports.
require "../core"
require "./scheme/base"
require "./scheme/cxr"
require "./scheme/write"
require "./sql"

Creme::Embedded.add "creme/sxql.sld", {{ read_file("#{__DIR__}/../../../modules/creme/sxql.sld") }}
