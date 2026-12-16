# (creme cgi), generated from modules/creme/cgi.sld by `make libs`:
# do not edit. `require "creme/library/cgi"` compiles it into a
# program, with every library it imports.
require "../core"
require "./html"
require "./scheme/base"
require "./string"

Creme::Embedded.add "creme/cgi.sld", {{ read_file("#{__DIR__}/../../../modules/creme/cgi.sld") }}
