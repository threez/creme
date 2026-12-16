# (scheme r5rs), generated from modules/scheme/r5rs.sld by `make libs`:
# do not edit. `require "creme/library/scheme/r5rs"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/scheme/r5rs"

Creme::Embedded.add "scheme/r5rs.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/r5rs.sld") }}
