# (creme oauth2), generated from modules/creme/oauth2.sld by `make libs`:
# do not edit. `require "creme/library/oauth2"` compiles it into a
# program, with every library it imports.
require "../core"
require "./data"
require "./digest"
require "./extra"
require "./http"
require "./mime"
require "./scheme/base"
require "./scheme/cxr"
require "./scheme/time"
require "./secure-random"
require "./string"
require "./uri"

Creme::Embedded.add "creme/oauth2.sld", {{ read_file("#{__DIR__}/../../../modules/creme/oauth2.sld") }}
