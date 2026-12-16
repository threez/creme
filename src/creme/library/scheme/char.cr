# (scheme char), generated from modules/scheme/char.sld by `make libs`:
# do not edit. `require "creme/library/scheme/char"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/scheme/char"

Creme::Embedded.add "scheme/char.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/char.sld") }}
