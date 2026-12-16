# (scheme write), generated from modules/scheme/write.sld by `make libs`:
# do not edit. `require "creme/library/scheme/write"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/scheme/base"

Creme::Embedded.add "scheme/write.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/write.sld") }}
