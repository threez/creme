# (creme bigdecimal), generated from modules/creme/bigdecimal.sld by `make libs`:
# do not edit. `require "creme/library/bigdecimal"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/big_decimal"

Creme::Embedded.add "creme/bigdecimal.sld", {{ read_file("#{__DIR__}/../../../modules/creme/bigdecimal.sld") }}
