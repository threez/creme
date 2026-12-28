# (creme env), generated from modules/creme/env.sld by `make libs`:
# do not edit. `require "creme/library/env"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/env"
require "./scheme/base"

Creme::Embedded.add "creme/env.sld", {{ read_file("#{__DIR__}/../../../modules/creme/env.sld") }}
