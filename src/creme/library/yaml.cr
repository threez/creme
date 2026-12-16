# (creme yaml), generated from modules/creme/yaml.sld by `make libs`:
# do not edit. `require "creme/library/yaml"` compiles it into a
# program, with every library it imports.
require "../core"
require "../modules/creme/yaml"

Creme::Embedded.add "creme/yaml.sld", {{ read_file("#{__DIR__}/../../../modules/creme/yaml.sld") }}
