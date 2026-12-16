# (scheme case-lambda), generated from modules/scheme/case-lambda.sld by `make libs`:
# do not edit. `require "creme/library/scheme/case-lambda"` compiles it into a
# program, with every library it imports.
require "../../core"
require "../../modules/scheme/case_lambda"

Creme::Embedded.add "scheme/case-lambda.sld", {{ read_file("#{__DIR__}/../../../../modules/scheme/case-lambda.sld") }}
