# ===========================================================================
# json module: parse/stringify
#
# Arrays decode to SchemeVector; objects decode to an alist of (key . value)
# conses, usable directly with assoc/cdr/set-cdr!/car.
# ===========================================================================

require "json"

# Plain data: JSON as most programs want to read it. An object is an alist
# with symbol keys, `((id . 7) (title . "x"))`; an array is a list, so
# map/filter/length work on it directly; null is #f. (json-read keeps
# creme's own mapping: vectors, string keys, null as '().)
#
# Back to JSON, a proper list whose elements are all pairs with symbol cars
# is an object (the first occurrence of a key wins), any other list or a
# vector an array, '() an empty array, a symbol a string. A lone pair with
# a symbol car, (k . v), is a one-key object; another dotted list, such as
# ("a" . "b"), an array of its parts. A procedure, or anything else that is
# not data, is null. Keys are symbols, not strings, so rows a program builds
# itself, (list "Fix" 3), stay arrays.
module Creme::JsonData
  extend self

  # What (creme data)'s json-empty-object is: written as {}, which '() (an
  # empty array) cannot say.
  EMPTY_OBJECT = SchemeBox.new("json-empty-object", 0, "#<json-empty-object>")

  # `exact`: null reads as the eof object (what (creme data) calls json-null) and {} as EMPTY_OBJECT, so writing
  # the data back gives the same JSON; otherwise null is #f and {} is '(), as most programs want.
  def to_data(v : JSON::Any, exact : Bool = false) : SchemeValue
    case raw = v.raw
    when Nil     then exact ? EOF : FALSE
    when Bool    then SchemeBool.of(raw)
    when Int64   then Creme.to_scheme(raw)
    when Float64 then Creme.to_scheme(raw)
    when String  then SchemeStr.new(raw)
    when Array(JSON::Any)
      Creme.a_to_list(raw.map { |e| to_data(e, exact) })
    when Hash(String, JSON::Any)
      return EMPTY_OBJECT if exact && raw.empty?
      Creme.a_to_list(raw.map { |k, e| Cons.new(SchemeSym.of(k), to_data(e, exact)).as(SchemeValue) })
    else
      FALSE
    end
  end

  # JSON text straight to data, as to_data(JSON.parse(text)) gives it, but numbers JSON::Any cannot hold read too: an
  # integer past Int64 as an exact bignum, a float past Float64's range as +inf.0/-inf.0 (or 0.0 below it), as
  # Python's json reads them. A repeated key keeps its first place and its last value.
  def parse(text : String, exact : Bool = false) : SchemeValue
    pull = JSON::PullParser.new(text)
    value = read_value(pull, exact)
    pull.raise "unexpected content after the value" unless pull.kind.eof?
    value
  end

  private def read_value(pull : JSON::PullParser, exact : Bool) : SchemeValue
    case pull.kind
    when .null?
      pull.read_null
      exact ? EOF : FALSE
    when .bool?   then SchemeBool.of(pull.read_bool)
    when .int?    then number(pull) { |raw| integer(raw) }
    when .float?  then number(pull) { |raw| Creme.to_scheme(float(raw)) }
    when .string? then SchemeStr.new(pull.read_string)
    when .begin_array?
      items = [] of SchemeValue
      pull.read_array { items << read_value(pull, exact) }
      Creme.a_to_list(items)
    when .begin_object?
      members = {} of String => SchemeValue
      pull.read_object { |key| members[key] = read_value(pull, exact) }
      return EMPTY_OBJECT if exact && members.empty?
      Creme.a_to_list(members.map { |k, e| Cons.new(SchemeSym.of(k), e).as(SchemeValue) })
    else
      pull.raise "unexpected #{pull.kind}"
    end
  end

  private def number(pull : JSON::PullParser, & : String -> SchemeValue) : SchemeValue
    value = yield pull.raw_value
    pull.read_next
    value
  end

  private def integer(raw : String) : SchemeValue
    if n = raw.to_i64?
      Creme.to_scheme(n)
    else
      SchemeBigInt.new(BigInt.new(raw))
    end
  end

  private def float(raw : String) : Float64
    if f = raw.to_f64?
      return f
    end
    negative = raw.starts_with?('-')
    tiny = raw.downcase.includes?("e-")
    if tiny
      negative ? -0.0 : 0.0
    else
      negative ? -Float64::INFINITY : Float64::INFINITY
    end
  end

  def to_json(v : SchemeValue) : JSON::Any
    case v
    when SchemeNil    then JSON::Any.new([] of JSON::Any)
    when SchemeVector then JSON::Any.new(v.value.map { |e| to_json(e) })
    when Cons         then pair_to_json(v)
    when SchemeBox    then v.tag == "json-empty-object" ? JSON::Any.new({} of String => JSON::Any) : JSON::Any.new(nil)
    else                   scalar_to_json(v)
    end
  end

  private def scalar_to_json(v : SchemeValue) : JSON::Any
    case v
    when SchemeBool     then JSON::Any.new(v.value?)
    when SchemeInt      then JSON::Any.new(v.value)
    when SchemeBigInt   then JSON::Any.new(v.value.to_s)
    when SchemeFloat    then float(v.value)
    when SchemeRational then float(v.numerator.to_f / v.denominator.to_f)
    when SchemeStr      then JSON::Any.new(v.value)
    when SchemeSym      then JSON::Any.new(v.name)
    when SchemeChar     then JSON::Any.new(v.value.to_s)
    else                     JSON::Any.new(nil)
    end
  end

  private def float(f : Float64) : JSON::Any
    f.finite? ? JSON::Any.new(f) : JSON::Any.new(f.to_s)
  end

  # (1 2 . 3) as [1, 2, 3].
  private def dotted_parts(v : Cons) : Array(SchemeValue)
    parts = [] of SchemeValue
    rest = v.as(SchemeValue)
    while rest.is_a?(Cons)
      parts << rest.car
      rest = rest.cdr
    end
    parts << rest unless rest.is_a?(SchemeNil)
    parts
  end

  private def pair_to_json(v : Cons) : JSON::Any
    unless Creme.proper_list?(v)
      if (key = v.car).is_a?(SchemeSym) && !v.cdr.is_a?(Cons)
        return JSON::Any.new({key.name => to_json(v.cdr)})
      end
      return JSON::Any.new(dotted_parts(v).map { |e| to_json(e) })
    end
    elems = Creme.list_to_a(v)
    if elems.all? { |e| e.is_a?(Cons) && e.car.is_a?(SchemeSym) }
      hash = {} of String => JSON::Any
      elems.each do |e|
        pair = e.as(Cons)
        key = pair.car.as(SchemeSym).name
        hash[key] = to_json(pair.cdr) unless hash.has_key?(key)
      end
      JSON::Any.new(hash)
    else
      JSON::Any.new(elems.map { |e| to_json(e) })
    end
  end
end

module Creme::Builtins::JsonLibrary
  extend self
  include Creme::BuiltinHelpers

  # (json->data string) -> plain data (see Creme::JsonData).
  # (json->data string 'exact) keeps null and {} apart from false and [].
  @[Creme::SchemeFn("json->data", min: 1, max: 2)]
  def json_to_data(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    s = args[0]
    raise SchemeRuntimeError.new("json->data: expected string, got #{s.write_string}") unless s.is_a?(SchemeStr)
    exact = false
    if mode = args[1]?
      unless mode.is_a?(SchemeSym) && mode.name == "exact"
        raise SchemeRuntimeError.new("json->data: expected 'exact, got #{mode.write_string}")
      end
      exact = true
    end
    Creme::JsonData.parse(s.value, exact)
  rescue ex : JSON::ParseException
    raise SchemeRuntimeError.new("json->data: invalid json: #{ex.message}")
  end

  # (data->json value) -> a JSON string; (data->json value 'pretty)
  # indents it.
  # (json-empty-object) -> the value data->json writes as {}.
  @[Creme::SchemeFn("json-empty-object", min: 0, max: 0)]
  def json_empty_object(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    Creme::JsonData::EMPTY_OBJECT.as(SchemeValue)
  end

  @[Creme::SchemeFn("data->json", min: 1, max: 2)]
  def data_to_json(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    json = Creme::JsonData.to_json(args[0])
    pretty = args[1]?
    if pretty && !(pretty.is_a?(SchemeSym) && pretty.name == "pretty")
      raise SchemeRuntimeError.new("data->json: the second argument is 'pretty, got #{pretty.write_string}")
    end
    SchemeStr.new(pretty ? json.to_pretty_json : json.to_json)
  end

  @[Creme::SchemeFn("json-read", min: 1, max: 1)]
  def json_read(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    s = args[0]
    raise SchemeRuntimeError.new("json-read: expected string, got #{s.write_string}") unless s.is_a?(SchemeStr)
    Creme.to_scheme(JSON.parse(s.value))
  rescue ex : JSON::ParseException
    raise SchemeRuntimeError.new("json-read: invalid json: #{ex.message}")
  end

  @[Creme::SchemeFn("json-write", min: 1, max: 1)]
  def json_write_builtin(interp : Interpreter, env : Env, args : Array(SchemeValue)) : SchemeValue
    SchemeStr.new(JSON.build { |json| json_write(args[0], json, "json-write") })
  end

  # A Cons is written as a JSON object when it's a proper list whose every
  # element is itself a (string . value) pair — i.e. it looks like an alist
  # produced by json-read. Otherwise a proper list is written as a JSON
  # array, so plain Scheme lists round-trip through stringify too.
  private def json_alist?(v : SchemeValue) : Bool
    return false unless Creme.proper_list?(v)
    elems = Creme.list_to_a(v)
    return false if elems.empty?
    elems.all? { |e| e.is_a?(Cons) && e.car.is_a?(SchemeStr) }
  end

  private def json_write(v : SchemeValue, json : JSON::Builder, who : String) : Nil
    case v
    when SchemeNil
      json.null
    when SchemeBool
      json.bool(v.value?)
    when SchemeInt
      json.number(v.value)
    when SchemeBigInt
      json.number(v.value)
    when SchemeFloat
      json.number(v.value)
    when SchemeStr
      json.string(v.value)
    when SchemeChar
      json.string(v.value.to_s)
    when SchemeVector
      json.array do
        v.value.each { |e| json_write(e, json, who) }
      end
    when Cons
      if json_alist?(v)
        json.object do
          Creme.list_to_a(v).each do |pair|
            entry = pair.as(Cons)
            json.field(entry.car.as(SchemeStr).value) { json_write(entry.cdr, json, who) }
          end
        end
      else
        raise SchemeRuntimeError.new("#{who}: cannot serialize improper list") unless Creme.proper_list?(v)
        json.array do
          Creme.list_to_a(v).each { |e| json_write(e, json, who) }
        end
      end
    else
      raise SchemeRuntimeError.new("#{who}: cannot serialize #{v.write_string}")
    end
  end
end

module Creme
  class Interpreter
    register_library ["creme", "builtin", "json"], Creme::Builtins::JsonLibrary
  end
end
