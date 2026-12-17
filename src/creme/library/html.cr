# (creme html), generated from modules/creme/html.sld by `make libs`:
# do not edit. `require "creme/library/html"` compiles it into a
# program, with every library it imports.
require "../core"
require "./css"
require "./html-entities"
require "./regex"
require "./scheme/base"
require "./scheme/char"
require "./scheme/write"
require "./string"

Creme::Embedded.add "creme/html.sld", {{ read_file("#{__DIR__}/../../../modules/creme/html.sld") }}
