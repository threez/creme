# (creme sort), generated from modules/creme/sort.sld by `make libs`:
# do not edit. `require "creme/library/sort"` compiles it into a
# program, with every library it imports.
require "../core"
require "./extra"
require "./scheme/base"

Creme::Embedded.add "creme/sort.sld", {{ read_file("#{__DIR__}/../../../modules/creme/sort.sld") }}
