# (creme process), generated from modules/creme/process.sld by `make libs`:
# do not edit. `require "creme/library/process"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/process"
require "./scheme/base"
require "./scheme/cxr"

Creme::Embedded.add "creme/process.sld", {{ read_file("#{__DIR__}/../../../modules/creme/process.sld") }}
