# (scheme inexact), generated from modules/scheme/inexact.sld by `make libs`:
# do not edit. `require "creme/library/scheme/inexact"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/scheme/inexact"

Creme::Embedded.add "scheme/inexact.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/inexact.sld") }}
