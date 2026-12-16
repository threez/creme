# (creme regex), generated from modules/creme/regex.sld by `make libs`:
# do not edit. `require "creme/library/regex"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/regex"

Creme::Embedded.add "creme/regex.sld", {{ read_file("#{__DIR__}/../../../modules/creme/regex.sld") }}
