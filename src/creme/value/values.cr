# ===========================================================================
# SchemeValue model (sealed class hierarchy + cons cells)
# ===========================================================================

module Creme
  # Where a form came from in source text — attached only to Cons (per-form
  # granularity), never to SchemeSym (interned/singleton-per-name, so it can't
  # carry per-occurrence position).
  record SourcePos, file : String, line : Int32, col : Int32

  # Cycle guard for Cons/SchemeVector's own write_seq (below) -- an
  # ANCESTOR stack (object_ids of containers currently being written,
  # pushed on entry to write_seq / popped on exit, via with_write_seq_
  # ancestor), not a whole-traversal visited set: this only needs to stop
  # re-descending into a container that's already an ancestor of itself
  # (a genuine cycle) -- same technique icecreme's own creme_equal/
  # write_value_shared (icecreme/builtins.c) use for the identical problem,
  # applied there for equal?/write-shared instead of display/write.
  # Deliberately at MODULE scope (not inside SchemeBaseValue, which is
  # `include`d by both Cons and SchemeVector -- a class variable declared
  # in a module gets a SEPARATE copy per including class in Crystal, which
  # would miss a cycle spanning both types, e.g. a vector containing a
  # pair that eventually points back to that same vector).
  #
  # This is NOT a faithful #n=/#n#-labeled printer the way icecreme's own
  # write-shared is -- it exists purely so plain `write`/`display`
  # TERMINATE on a circular value (a real, reachable bug: R7RS datum
  # labels can read one directly, and set-cdr!/vector-set! can build one
  # at runtime regardless) instead of hanging forever, printing "..."
  # for the repeated reference rather than re-descending into it.
  @@write_seq_ancestors = Set(UInt64).new

  def self.write_seq_ancestor?(id : UInt64) : Bool
    @@write_seq_ancestors.includes?(id)
  end

  def self.mark_write_seq_ancestor(id : UInt64) : Nil
    @@write_seq_ancestors << id
  end

  def self.unmark_write_seq_ancestor(id : UInt64) : Nil
    @@write_seq_ancestors.delete(id)
  end

  # The shared behavior every Scheme value provides. A module, not a base
  # class, so both `class` and `struct` value types can mix under the
  # `SchemeValue` union alias (see scheme/value/alias.cr) — Crystal forbids a
  # `struct` inheriting from a class, so the common surface lives in a mixin
  # instead. Every concrete value type `include`s this.
  module SchemeBaseValue
    # Human-readable form (strings unquoted).
    abstract def to_display(io : IO) : Nil

    # Read-back form (strings quoted/escaped). Defaults to to_display.
    def to_write(io : IO) : Nil
      to_display(io)
    end

    def display_string : String
      String.build { |io| to_display(io) }
    end

    def write_string : String
      String.build { |io| to_write(io) }
    end
  end

  # A value-type struct (not a class): an integer lives inline in its
  # container (Array(SchemeValue) slot, Cons.car, env value store) instead of
  # as a separately heap-allocated object, so integer arithmetic doesn't box
  # per result. Safe as a value type because SchemeInt is immutable and
  # eq?/eqv?/equal? compare it by value (helpers.cr), never by identity.
  #
  # Deliberately plain Int64, NOT RatInt — a struct's size is the size of
  # its largest field, and SchemeInt is by far the most-copied SchemeValue
  # variant (every loop counter, index, list element, ...), so widening it
  # to fit a 16-byte BigInt inline would have tripled sizeof(SchemeInt)
  # (8 -> 24 bytes) and, transitively, sizeof(SchemeValue) itself — a
  # measured ~40% slowdown across the board, even for programs that never
  # come near Int64's range. The overflow escape instead lives in the
  # sibling SchemeBigInt class below: a class is just an 8-byte pointer in
  # the SchemeValue union, so the common (never-overflows) case pays
  # nothing extra. See Creme.int_value, the canonicalizing entry point
  # that picks between the two.
  struct SchemeInt
    include SchemeBaseValue
    getter value : Int64

    def initialize(@value : Int64)
    end

    def to_display(io : IO) : Nil
      io << @value
    end
  end

  # The overflow escape for SchemeInt — an exact integer too large for
  # Int64, arbitrary-precision via Crystal's GMP-backed BigInt (require
  # "big"). A class (heap-allocated), not a struct, so it costs only a
  # pointer in the SchemeValue union rather than growing every SchemeValue
  # to fit a 16-byte BigInt inline (see SchemeInt's own doc comment).
  # Never publicly constructed directly (see Creme.int_value) — a
  # SchemeBigInt's value NEVER fits Int64 by construction, mirroring
  # icecreme's own T_BIGINT/make_bigint_from_mpz invariant exactly, so two
  # mathematically-equal exact integers are always represented identically
  # (both SchemeInt, or both SchemeBigInt) regardless of computation
  # history — this is what keeps scheme_equal?/scheme_eqv?/scheme_hash
  # correct without any special-casing for "which representation."
  class SchemeBigInt
    include SchemeBaseValue
    getter value : BigInt

    def initialize(@value : BigInt)
    end

    def to_display(io : IO) : Nil
      io << @value
    end
  end

  # Value-type struct (see SchemeInt) — immutable, value-compared.
  struct SchemeFloat
    include SchemeBaseValue
    getter value : Float64

    def initialize(@value : Float64)
    end

    def to_display(io : IO) : Nil
      v = @value
      if v.nan?
        io << "+nan.0"
      elsif v.infinite? == 1
        io << "+inf.0"
      elsif v.infinite? == -1
        io << "-inf.0"
      elsif v.abs < 1e15 && v == v.to_i64
        io << '-' if v.zero? && v.sign_bit < 0 # -0.0: to_i64 drops the sign
        io << v.to_i64 << ".0"
      else
        io << v
      end
    end
  end

  class SchemeStr
    include SchemeBaseValue
    # Crystal String is immutable, so string-set!/string-fill!/string-copy!
    # reassign this property to a newly-built String rather than mutating
    # in place the way SchemeVector's Array-backed value can.
    getter value : String

    # The last position char_at/byte_index found in a string past ASCII:
    # the char index in the high 32 bits, its byte offset in the low 32.
    # Crystal's String#[](Int) walks from the start each time, so a loop
    # over such a string was quadratic; from here a step forward or back
    # costs one character. One Int64, read and written whole, so fibers on
    # other threads see an old position or a new one, never half of each.
    @cursor : Int64 = 0_i64
    # Whether value is valid UTF-8: 0 not known yet, 1 yes, 2 no.
    @utf8 : Int8 = 0_i8

    def initialize(@value : String)
    end

    def value=(v : String) : String
      @cursor = 0_i64
      @utf8 = 0_i8
      @value = v
    end

    # Every character one byte (ASCII, or bytes that are no UTF-8, each a
    # character of its own): char index = byte index. Not String#ascii_only?,
    # which reads every byte of such a string on each call; String#size
    # counts once and keeps the count.
    private def one_byte_chars?(v : String) : Bool
      v.bytesize == v.size
    end

    # Whether value is valid UTF-8, checked once per string.
    def valid_utf8? : Bool
      @utf8 = @value.valid_encoding? ? 1_i8 : 2_i8 if @utf8 == 0
      @utf8 == 1
    end

    # The byte offset of char index idx (0 <= idx <= size).
    def byte_index(idx : Int32) : Int32
      v = @value
      return idx if one_byte_chars?(v)
      cursor = @cursor
      c = (cursor >> 32).to_i32
      b = (cursor & 0xFFFFFFFF_i64).to_i32
      c, b = 0, 0 if idx < c && idx < c - idx
      if idx < c && !valid_utf8?
        c, b = 0, 0 # walking back through bytes that are no UTF-8 may not retrace the forward steps
      end
      reader = Char::Reader.new(v, pos: b)
      while c < idx
        reader.next_char
        c += 1
      end
      while c > idx
        reader.previous_char
        c -= 1
      end
      b = reader.pos
      @cursor = (c.to_i64 << 32) | b.to_i64
      b
    end

    # (string-ref s idx) for an index already checked against size.
    # The char index of a character starting at byte offset `byte`: the
    # reverse of byte_index, walking from the same cached position (a
    # regexp's match from a start index lies just past it).
    def char_index(byte : Int32) : Int32
      v = @value
      return byte if one_byte_chars?(v)
      cursor = @cursor
      c = (cursor >> 32).to_i32
      b = (cursor & 0xFFFFFFFF_i64).to_i32
      c, b = 0, 0 if byte < b && (byte < b - byte || !valid_utf8?)
      reader = Char::Reader.new(v, pos: b)
      while reader.pos < byte
        reader.next_char
        c += 1
      end
      while reader.pos > byte
        reader.previous_char
        c -= 1
      end
      @cursor = (c.to_i64 << 32) | reader.pos.to_i64
      c
    end

    def char_at(idx : Int32) : Char
      v = @value
      if one_byte_chars?(v)
        byte = v.to_unsafe[idx]
        return byte < 0x80 ? byte.unsafe_chr : Char::REPLACEMENT # a byte that is no UTF-8, as String#char_at reads it
      end
      Char::Reader.new(v, pos: byte_index(idx)).current_char
    end

    # (substring s from to) for indices already checked.
    def char_slice(from : Int32, to : Int32) : String
      v = @value
      return v.byte_slice(from, to - from) if one_byte_chars?(v)
      start = byte_index(from)
      v.byte_slice(start, byte_index(to) - start)
    end

    def to_display(io : IO) : Nil
      io << @value
    end

    def to_write(io : IO) : Nil
      io << '"'
      @value.each_char do |char|
        case char
        when '"'  then io << "\\\""
        when '\\' then io << "\\\\"
        when '\n' then io << "\\n"
        when '\t' then io << "\\t"
        when '\r' then io << "\\r"
        when '\0' then io << "\\0"
        else           io << char
        end
      end
      io << '"'
    end
  end

  class SchemeSym
    include SchemeBaseValue
    getter name : String

    # Set ONLY on a deliberately non-interned SchemeSym instance minted by
    # syntax_rules.cr's apply_hygiene for a macro template's free reference
    # (to a special form/global/macro) that resolves at the macro's OWN
    # definition point — never on an ordinary SchemeSym.of-interned
    # instance (which is shared process-wide by name, so mutating this
    # flag on one would incorrectly mark every use of that name). Deliberately
    # NOT a renamed name (unlike a hygienic BINDER rename): this symbol's
    # `.name`/written form stays byte-identical to before hygiene, so any
    # OTHER consumer of the raw expanded s-expression that only looks at
    # `.name` (the self-hosted-compiler bridge, expand-if-macro
    # introspection, an eventual icecreme-side hygiene implementation) sees
    # exactly what it always has — this flag only has meaning to THIS
    # SAME process's own analyzer (analyzer.cr's analyze_cons/analyze_app/
    # analyze_var/analyze_set), which checks it (by object, not by name) to
    # force resolution back to this reference's definition-time meaning,
    # bypassing whatever the use site's own local scope contains.
    property? forced_free_ref : Bool = false

    @@table = {} of String => SchemeSym
    @@table_mutex = Mutex.new

    # Interning is process-wide and reached from every Fiber (any code path
    # that calls string->symbol/gensym/read, not just compile-time literals),
    # so under -Dpreview_mt with more than one OS thread two Fibers can call
    # this at literally the same instant — an unsynchronized Hash write here
    # corrupts the table (segfaults observed in practice under real
    # multi-core parallelism, harmless under single-OS-thread cooperative
    # fiber scheduling since writes never truly overlap there).
    def self.of(name : String) : SchemeSym
      @@table_mutex.synchronize { @@table[name] ||= SchemeSym.new(name) }
    end

    # Only SchemeSym.of should be used externally; kept public for interning table.
    def initialize(@name : String)
    end

    def to_display(io : IO) : Nil
      io << @name
    end

    # A symbol whose name would not read back as the same identifier if
    # written bare — contains whitespace/parens/quote-family characters, a
    # literal backslash or vertical line, or is empty — must be |...|
    # vertical-bar-escaped so write/read round-trip to the identical symbol,
    # per R7RS §6.5's own guarantee. Ordinary identifiers (the vast
    # majority) pass through unescaped, matching every other Scheme writer.
    private def needs_pipe_escape? : Bool
      return true if @name.empty?
      @name.each_char do |char|
        case char
        when ' ', '\t', '\r', '\n', '(', ')', '[', ']', '"', ';', '\'', '`', ',', '|', '\\'
          return true
        end
      end
      false
    end

    def to_write(io : IO) : Nil
      unless needs_pipe_escape?
        io << @name
        return
      end
      io << '|'
      @name.each_char do |char|
        case char
        when '|'  then io << "\\|"
        when '\\' then io << "\\\\"
        else           io << char
        end
      end
      io << '|'
    end
  end

  class SchemeBool
    include SchemeBaseValue
    getter? value : Bool

    def initialize(@value : Bool)
    end

    def to_display(io : IO) : Nil
      io << (@value ? "#t" : "#f")
    end
  end

  TRUE  = SchemeBool.new(true)
  FALSE = SchemeBool.new(false)

  class SchemeBool
    def self.of(b : Bool) : SchemeBool
      b ? TRUE : FALSE
    end
  end

  class SchemeNil
    include SchemeBaseValue

    def to_display(io : IO) : Nil
      io << "()"
    end
  end

  NIL = SchemeNil.new

  # Value-type struct (see SchemeInt) — immutable, value-compared.
  struct SchemeChar
    include SchemeBaseValue
    getter value : Char

    def initialize(@value : Char)
    end

    def to_display(io : IO) : Nil
      io << @value
    end

    def to_write(io : IO) : Nil
      io << "#\\"
      case @value
      when ' '      then io << "space"
      when '\n'     then io << "newline"
      when '\t'     then io << "tab"
      when '\r'     then io << "return"
      when '\0'     then io << "null"
      when '\a'     then io << "alarm"
      when '\b'     then io << "backspace"
      when '\u{7F}' then io << "delete"
      when '\u{1B}' then io << "escape"
      else               io << @value
      end
    end
  end

  class Cons
    include SchemeBaseValue
    property car : SchemeValue
    property cdr : SchemeValue
    property pos : SourcePos?

    def initialize(@car : SchemeValue, @cdr : SchemeValue, @pos : SourcePos? = nil)
    end

    def to_display(io : IO) : Nil
      write_seq(io, false)
    end

    def to_write(io : IO) : Nil
      write_seq(io, true)
    end

    private def write_seq(io : IO, write_mode : Bool) : Nil
      if Creme.write_seq_ancestor?(object_id)
        io << "..."
        return
      end
      io << '('
      cur : SchemeValue = self
      first = true
      pushed = [] of UInt64
      begin
        while cur.is_a?(Cons)
          id = cur.object_id
          if Creme.write_seq_ancestor?(id)
            io << (first ? "..." : " ...")
            cur = NIL
            break
          end
          Creme.mark_write_seq_ancestor(id)
          pushed << id
          io << ' ' unless first
          first = false
          if write_mode
            cur.car.to_write(io)
          else
            cur.car.to_display(io)
          end
          cur = cur.cdr
        end
        unless cur.is_a?(SchemeNil)
          io << " . "
          if write_mode
            cur.to_write(io)
          else
            cur.to_display(io)
          end
        end
      ensure
        pushed.each { |pid| Creme.unmark_write_seq_ancestor(pid) }
      end
      io << ')'
    end
  end

  # A marker bound in @base_env and @global (and hence importable/exportable/renameable
  # like any other identifier) for each core syntactic keyword (if, set!,
  # lambda, let, ...). Carries no behavior itself — the analyzer (analyze_cons)
  # checks `bound.is_a?(SchemeSpecialForm)` to decide whether a head still means
  # the special form or has been shadowed by a local define, a define-syntax, or
  # an import — e.g. R7RS's own
  # (import (except (scheme base) set!) (rename (my lib) (put! set!)))
  # idiom, where `set!` must resolve to the renamed import, not the
  # built-in special form.
  # Its integer tag lets the analyzer dispatch on an enum (a cheap integer
  # compare / jump table) instead of matching the head symbol's name against ~40
  # string literals. Aliases collapse to one member (lambda/λ, delay/delay-force,
  # letrec/letrec*, include/include-ci, let-syntax/letrec-syntax,
  # unquote/unquote-splicing); the analyzer reads `head.name` inside those arms
  # for the sub-distinctions it needs.
  enum SpecialForm
    Quote
    Quasiquote
    Unquote
    If
    Cond
    Case
    When
    Unless
    CondExpand
    Define
    Defmacro
    DefineRecordType
    DefineSyntax
    DefineLibrary
    Import
    DefineValues
    LetValues
    LetStarValues
    LetSyntax
    SetBang
    Lambda
    CaseLambda
    Delay
    Parameterize
    Guard
    Let
    LetStar
    Letrec
    Do
    Begin
    And
    Or
    Include
  end

  # Every special-form keyword string → its SpecialForm tag. Source of truth for
  # what the analyzer treats as a keyword (see SPECIAL_FORM_NAMES, which is
  # derived from these keys). The analyzer consults this table directly for a
  # head that isn't bound as a marker in the current env (e.g. a fresh library
  # env), so a keyword like "delay-force" is recognized even without a marker.
  SPECIAL_FORM_KEYWORDS = {
    "quote"              => SpecialForm::Quote,
    "quasiquote"         => SpecialForm::Quasiquote,
    "unquote"            => SpecialForm::Unquote,
    "unquote-splicing"   => SpecialForm::Unquote,
    "if"                 => SpecialForm::If,
    "cond"               => SpecialForm::Cond,
    "case"               => SpecialForm::Case,
    "when"               => SpecialForm::When,
    "unless"             => SpecialForm::Unless,
    "cond-expand"        => SpecialForm::CondExpand,
    "define"             => SpecialForm::Define,
    "defmacro"           => SpecialForm::Defmacro,
    "define-record-type" => SpecialForm::DefineRecordType,
    "define-syntax"      => SpecialForm::DefineSyntax,
    "define-library"     => SpecialForm::DefineLibrary,
    "import"             => SpecialForm::Import,
    "define-values"      => SpecialForm::DefineValues,
    "let-values"         => SpecialForm::LetValues,
    "let*-values"        => SpecialForm::LetStarValues,
    "let-syntax"         => SpecialForm::LetSyntax,
    "letrec-syntax"      => SpecialForm::LetSyntax,
    "set!"               => SpecialForm::SetBang,
    "lambda"             => SpecialForm::Lambda,
    "λ"                  => SpecialForm::Lambda,
    "case-lambda"        => SpecialForm::CaseLambda,
    "delay"              => SpecialForm::Delay,
    "delay-force"        => SpecialForm::Delay,
    "parameterize"       => SpecialForm::Parameterize,
    "guard"              => SpecialForm::Guard,
    "let"                => SpecialForm::Let,
    "let*"               => SpecialForm::LetStar,
    "letrec"             => SpecialForm::Letrec,
    "letrec*"            => SpecialForm::Letrec,
    "do"                 => SpecialForm::Do,
    "begin"              => SpecialForm::Begin,
    "and"                => SpecialForm::And,
    "or"                 => SpecialForm::Or,
    "include"            => SpecialForm::Include,
    "include-ci"         => SpecialForm::Include,
  }

  class SchemeSpecialForm
    include SchemeBaseValue
    getter name : String
    getter kind : SpecialForm

    def initialize(@name : String)
      @kind = SPECIAL_FORM_KEYWORDS[@name]
    end

    def to_display(io : IO) : Nil
      io << "#<special-form:" << @name << '>'
    end
  end

  class Macro
    include SchemeBaseValue
    getter params : Array(String)
    getter rest : String?
    getter body : Array(SchemeValue)
    getter env : Env
    property name : String

    def initialize(@params : Array(String), @rest : String?, @body : Array(SchemeValue), @env : Env, @name : String = "macro")
    end

    def to_display(io : IO) : Nil
      io << "#<macro:" << @name << '>'
    end
  end

  class Builtin
    include SchemeBaseValue
    getter name : String
    getter fn : Array(SchemeValue) -> SchemeValue
    getter min_arity : Int32
    getter max_arity : Int32

    def initialize(@name : String, @min_arity : Int32, @max_arity : Int32, &@fn : Array(SchemeValue) -> SchemeValue)
    end

    def to_display(io : IO) : Nil
      io << "#<builtin:" << @name << '>'
    end
  end

  class SchemeVector
    include SchemeBaseValue
    getter value : Array(SchemeValue)

    def initialize(@value : Array(SchemeValue) = [] of SchemeValue)
    end

    def to_display(io : IO) : Nil
      write_seq(io, false)
    end

    def to_write(io : IO) : Nil
      write_seq(io, true)
    end

    private def write_seq(io : IO, write_mode : Bool) : Nil
      if Creme.write_seq_ancestor?(object_id)
        io << "..."
        return
      end
      io << "#("
      id = object_id
      Creme.mark_write_seq_ancestor(id)
      begin
        @value.each_with_index do |v, i|
          io << ' ' if i > 0
          if write_mode
            v.to_write(io)
          else
            v.to_display(io)
          end
        end
      ensure
        Creme.unmark_write_seq_ancestor(id)
      end
      io << ')'
    end
  end

  # Doubles as R7RS's bytevector type and an opaque-binary-data type (e.g. a
  # SQL BLOB column), modeled on CHICKEN Scheme's blob type — distinct from
  # SchemeStr so binary data never gets silently reinterpreted as text.
  # Lives here rather than in a module file since it wraps a plain Crystal
  # primitive (Bytes) and is shared across modules (sql, convert.cr), not
  # tied to one external library the way SchemeRegex/SchemeDBConnection/
  # SchemeBigDecimal are. Crystal's Bytes (Slice(UInt8)) already supports
  # in-place index assignment, so bytevector-u8-set! needs no new mutation
  # capability here — only a new builtin (see bytevectors.cr).
  class SchemeBlob
    include SchemeBaseValue
    getter value : Bytes

    def initialize(@value : Bytes)
    end

    def to_display(io : IO) : Nil
      io << "#<blob:" << @value.size << " bytes>"
    end

    # R7RS bytevectors print as #u8(1 2 3 ...) under both display and write
    # — the bytes ARE the printable content, unlike an opaque SQL blob, so
    # this deliberately overrides the more opaque to_display above.
    def to_write(io : IO) : Nil
      io << "#u8("
      @value.each_with_index { |byte, i| io << ' ' if i > 0; io << byte }
      io << ')'
    end
  end

  # A single distinguished value returned by read-char/read-line/read-string
  # at end-of-input, and recognized by eof-object? — same singleton pattern
  # as NIL/TRUE/FALSE.
  class SchemeEof
    include SchemeBaseValue

    def to_display(io : IO) : Nil
      io << "#<eof>"
    end
  end

  EOF = SchemeEof.new

  # Wraps a Crystal IO as an R7RS port. `input`/`output` are independent
  # (a port is never both in this implementation, matching how
  # open-input-file/open-output-file each hand back a single-direction
  # port) so input-port?/output-port? are simple flag checks rather than
  # capability probes on the underlying IO.
  class SchemePort
    include SchemeBaseValue
    # Reassignable (not just gettable) so `read` can swap in a fresh
    # IO::Memory holding whatever's left unconsumed after parsing one
    # datum — see Interpreter#read_one_form.
    property io : IO
    getter? input : Bool
    getter? output : Bool
    property? closed : Bool = false
    # true for a bytevector port (open-input-bytevector/open-output-
    # bytevector), false for a textual (string/file) port — read-u8/
    # write-u8/read-bytevector/etc. only operate on binary ports, and
    # binary-port?/textual-port? are simple flag checks against this.
    getter? binary : Bool

    def initialize(@io : IO, @input : Bool, @output : Bool, @binary : Bool = false)
    end

    def to_display(io : IO) : Nil
      kind = @input ? "input" : "output"
      io << "#<" << kind << "-port" << (@closed ? " closed" : "") << '>'
    end
  end

  # A memoized delay/force promise. `thunk_closure` (a 0-arg closure — the
  # register VM's compiled DelayNode always builds one, via Op::MakePromise)
  # holds the unevaluated body; `force` (an ordinary builtin, since forcing
  # needs no special evaluation rule) `apply`s it once, memoizes into
  # `value`, then clears it so the closure isn't held alive after the
  # promise is forced.
  class SchemePromise
    include SchemeBaseValue
    property? forced : Bool = false
    property value : SchemeValue = NIL
    property thunk_closure : SchemeValue?

    def initialize(@thunk_closure : SchemeValue)
    end

    # Builds an already-forced promise directly (make-promise on a non-
    # promise value) — no thunk ever needed.
    def initialize(*, forced_value : SchemeValue)
      @thunk_closure = nil
      @forced = true
      @value = forced_value
    end

    def to_display(io : IO) : Nil
      io << "#<promise" << (@forced ? " forced" : "") << '>'
    end
  end

  # An R7RS parameter object: a mutable current value plus an optional
  # converter procedure applied whenever the value changes (at creation and
  # on every `parameterize` rebind). Made callable via a dedicated arm in
  # Interpreter#apply so `(p)` reads the current value; mutation only
  # happens through `parameterize`, never by calling `p` with an argument.
  class SchemeParameter
    include SchemeBaseValue
    property value : SchemeValue
    property converter : SchemeValue?

    def initialize(@value : SchemeValue, @converter : SchemeValue? = nil)
    end

    def to_display(io : IO) : Nil
      io << "#<parameter>"
    end
  end

  # An "environment specifier" (R7RS §6.12) — a first-class handle on an
  # Env, returned by environment/scheme-report-environment/null-environment/
  # interaction-environment and consumed by eval's optional second
  # argument. The bindings themselves are still ordinary Env entries; this
  # is just enough of a wrapper to let Scheme code pass an Env around as a
  # value without exposing Env itself as a SchemeValue.
  class SchemeEnvironment
    include SchemeBaseValue
    getter env : Env

    def initialize(@env : Env)
    end

    def to_display(io : IO) : Nil
      io << "#<environment>"
    end
  end

  # Carries multiple return values from `values` to `call-with-values`. Only
  # ever produced by `values` when called with a count other than 1 — a
  # single-value `(values x)` returns x directly, not a wrapped one-element
  # SchemeValues, so `values` behaves transparently in ordinary (non
  # call-with-values) contexts, per R7RS.
  class SchemeValues
    include SchemeBaseValue
    getter items : Array(SchemeValue)

    def initialize(@items : Array(SchemeValue))
    end

    def to_display(io : IO) : Nil
      io << "#<values"
      @items.each { |v| io << ' ' << v.display_string }
      io << '>'
    end
  end

  # A captured escape continuation (call/cc). Only valid while its
  # originating call/cc frame is still live on the Crystal stack — see
  # Interpreter#apply's SchemeContinuation arm and the call_cc builtin's
  # @live_continuation_tags bookkeeping. Not a full re-entrant continuation:
  # invoking it after its call/cc has already returned raises
  # SchemeRuntimeError rather than resuming.
  class SchemeContinuation
    include SchemeBaseValue
    getter tag : Int64

    def initialize(@tag : Int64)
    end

    def to_display(io : IO) : Nil
      io << "#<continuation>"
    end
  end
end
