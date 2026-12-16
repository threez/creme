# (scheme base), generated from modules/scheme/base.sld by `make libs`:
# do not edit. `require "creme/library/scheme/base"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/scheme/base"

Creme::Embedded.add "scheme/base.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/base.sld") }}
