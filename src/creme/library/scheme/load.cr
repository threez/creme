# (scheme load), generated from modules/scheme/load.sld by `make libs`:
# do not edit. `require "creme/library/scheme/load"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/scheme/load"

Creme::Embedded.add "scheme/load.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/load.sld") }}
