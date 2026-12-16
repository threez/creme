# (creme xml), generated from modules/creme/xml.sld by `make libs`:
# do not edit. `require "creme/library/xml"` compiles it into a
# program, with every library it imports.
require "../core"
require "./cgi"
require "./html"
require "./scanner"
require "./scheme/base"
require "./scheme/char"
require "./scheme/write"

Creme::Embedded.add "creme/xml.sld", {{ read_file("#{__DIR__}/../../../modules/creme/xml.sld") }}
