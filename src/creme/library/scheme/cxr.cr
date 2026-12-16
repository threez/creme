# (scheme cxr), generated from modules/scheme/cxr.sld by `make libs`:
# do not edit. `require "creme/library/scheme/cxr"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/scheme/cxr"

Creme::Embedded.add "scheme/cxr.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/cxr.sld") }}
