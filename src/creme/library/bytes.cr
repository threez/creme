# (creme bytes), generated from modules/creme/bytes.sld by `make libs`:
# do not edit. `require "creme/library/bytes"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/bytes"
require "./scheme/base"

Creme::Embedded.add "creme/bytes.sld", {{ read_file("#{__DIR__}/../../../modules/creme/bytes.sld") }}
