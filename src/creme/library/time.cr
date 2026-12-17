# (creme time), generated from modules/creme/time.sld by `make libs`:
# do not edit. `require "creme/library/time"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/time"
require "./scheme/base"

Creme::Embedded.add "creme/time.sld", {{ read_file("#{__DIR__}/../../../modules/creme/time.sld") }}
