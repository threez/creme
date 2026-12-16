# (creme smtp), generated from modules/creme/smtp.sld by `make libs`:
# do not edit. `require "creme/library/smtp"` compiles it into a
# program, with every library it imports.
require "../core"
require "./digest"
require "./extra"
require "./regex"
require "./scheme/base"
require "./scheme/char"
require "./scheme/cxr"
require "./socket"
require "./string"

Creme::Embedded.add "creme/smtp.sld", {{ read_file("#{__DIR__}/../../../modules/creme/smtp.sld") }}
