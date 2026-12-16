# (scheme process-context), generated from modules/scheme/process-context.sld by `make libs`:
# do not edit. `require "creme/library/scheme/process-context"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/scheme/process_context"

Creme::Embedded.add "scheme/process-context.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/process-context.sld") }}
