# (creme html-entities), generated from modules/creme/html-entities.sld by `make libs`:
# do not edit. `require "creme/library/html-entities"` compiles it into a
# program, with every library it imports.
require "../core"
require "./hash-table"
require "./scheme/base"

Creme::Embedded.add "creme/html-entities.sld", {{ read_file("#{__DIR__}/../../../modules/creme/html-entities.sld") }}
