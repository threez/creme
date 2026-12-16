# (creme json), generated from modules/creme/json.sld by `make libs`:
# do not edit. `require "creme/library/json"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/json"

Creme::Embedded.add "creme/json.sld", {{ read_file("#{__DIR__}/../../../modules/creme/json.sld") }}
