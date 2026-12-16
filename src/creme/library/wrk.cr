# (creme wrk), generated from modules/creme/wrk.sld by `make libs`:
# do not edit. `require "creme/library/wrk"` compiles it into a
# program, with every library it imports.
require "../core"
require "./process"
require "./regex"
require "./scheme/base"
require "./scheme/cxr"

Creme::Embedded.add "creme/wrk.sld", {{ read_file("#{__DIR__}/../../../modules/creme/wrk.sld") }}
