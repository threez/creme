# (creme streak), generated from modules/creme/streak.sld by `make libs`:
# do not edit. `require "creme/library/streak"` compiles it into a
# program, with every library it imports.
require "../core"
require "./data"
require "./extra"
require "./scheme/base"
require "./scheme/cxr"
require "./time"

Creme::Embedded.add "creme/streak.sld", {{ read_file("#{__DIR__}/../../../modules/creme/streak.sld") }}
