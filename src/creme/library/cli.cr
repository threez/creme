# (creme cli), generated from modules/creme/cli.sld by `make libs`:
# do not edit. `require "creme/library/cli"` compiles it into a
# program, with every library it imports.
require "../core"
require "./extra"
require "./scheme/base"
require "./scheme/cxr"
require "./scheme/process-context"
require "./scheme/write"
require "./string"

Creme::Embedded.add "creme/cli.sld", {{ read_file("#{__DIR__}/../../../modules/creme/cli.sld") }}
