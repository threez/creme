# (scheme read), generated from modules/scheme/read.sld by `make libs`:
# do not edit. `require "creme/library/scheme/read"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/scheme/read"

Creme::Embedded.add "scheme/read.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/read.sld") }}
