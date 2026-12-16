# (scheme time), generated from modules/scheme/time.sld by `make libs`:
# do not edit. `require "creme/library/scheme/time"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/scheme/time"

Creme::Embedded.add "scheme/time.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/time.sld") }}
