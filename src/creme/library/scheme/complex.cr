# (scheme complex), generated from modules/scheme/complex.sld by `make libs`:
# do not edit. `require "creme/library/scheme/complex"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/scheme/complex"

Creme::Embedded.add "scheme/complex.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/complex.sld") }}
