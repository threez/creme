# (creme bench), generated from modules/creme/bench.sld by `make libs`:
# do not edit. `require "creme/library/bench"` compiles it into a
# program, with every library it imports.
require "../core"
require "./file"
require "./html"
require "./numfmt"
require "./prof"
require "./scheme/base"
require "./scheme/inexact"
require "./scheme/time"
require "./scheme/write"
require "./string"
require "./table"

Creme::Embedded.add "creme/bench.sld", {{ read_file("#{__DIR__}/../../../modules/creme/bench.sld") }}
