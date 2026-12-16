# (creme http), generated from modules/creme/http.sld by `make libs`:
# do not edit. `require "creme/library/http"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/http"
require "./regex"
require "./scheme/base"
require "./scheme/char"
require "./socket"
require "./string"

Creme::Embedded.add "creme/http.sld", {{ read_file("#{__DIR__}/../../../modules/creme/http.sld") }}
