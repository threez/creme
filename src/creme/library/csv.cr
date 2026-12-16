# (creme csv), generated from modules/creme/csv.sld by `make libs`:
# do not edit. `require "creme/library/csv"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/csv"

Creme::Embedded.add "creme/csv.sld", {{ read_file("#{__DIR__}/../../../modules/creme/csv.sld") }}
