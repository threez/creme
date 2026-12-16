# (creme uri), generated from modules/creme/uri.sld by `make libs`:
# do not edit. `require "creme/library/uri"` compiles it into a
# program, with every library it imports.
require "../core"
require "./cgi"
require "./regex"
require "./scheme/base"
require "./string"

Creme::Embedded.add "creme/uri.sld", {{ read_file("#{__DIR__}/../../../modules/creme/uri.sld") }}
