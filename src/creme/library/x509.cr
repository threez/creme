# (creme x509), generated from modules/creme/x509.sld by `make libs`:
# do not edit. `require "creme/library/x509"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/x509"

Creme::Embedded.add "creme/x509.sld", {{ read_file("#{__DIR__}/../../../modules/creme/x509.sld") }}
