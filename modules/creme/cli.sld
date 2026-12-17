;; ===========================================================================
;; (creme cli): declarative command-line flag parsing with auto -h/--help
;;
;; File-based library (resolved via library_search_path, same mechanism
;; (creme sxql)/(creme extra) use) rather than compiled into the interpreter
;; binary, since every export here is expressible in plain R7RS with no
;; opaque foreign object, stateful handle, or third-party Crystal library
;; involved — see modules/creme/extra.sld's own header comment for the same
;; rationale.
;;
;; Describe each flag as data, then parse (scheme process-context)'s
;; command-line against them in one call:
;;
;;   (import (scheme write) (creme cli))
;;   (define opts
;;     (cli "Profile the bench workloads"
;;          (list (flag "html" "--html" "Also write bench/prof.html")
;;                (flag "step-interval" "--step-interval"
;;                      "Sampling step interval" 'integer 200))))
;;   (if (cli-flag? opts "html") ...)
;;   (display (cli-get opts "step-interval"))
;;
;; `-h`/`--help` need no declaration — they're always recognized, print a
;; usage message generated from the flags above, and (exit 0). An
;; unrecognized flag, or a value flag given a value that doesn't parse as
;; its declared type, raises an error (same as any other user-facing script
;; error in this codebase).
;;
;;   (flag id names help)                 -> a 'boolean flag, default #f
;;   (flag id names help type)             -> a typed flag, type-default value
;;   (flag id names help type default)     -> fully explicit
;;   ... 'required #t                      -> a value flag that must be given
;;   ... 'repeat #t                        -> may be given several times: the
;;                                             list of its values in order
;;                                             (default '())
;;   ... 'choices '("a" "b")               -> the value must be one of these
;;   ... 'metavar "N"                      -> the value's name in the help
;;                                             (default: the id, upper-cased)
;;   (positional id help)                  -> a required positional argument
;;   (positional id help required?)        -> optional when required? is #f
;;   ... 'type 'integer / 'float           -> the value converted (a usage
;;                                             error when it is no such number)
;;   ... 'nargs '+ / '*                    -> the last positional takes all the
;;                                             remaining arguments, as a list
;;                                             ('+: at least one)
;;   ... 'choices '("a" "b")               -> must be one of these
;;   (command id names help spec ...)      -> a subcommand grouping its own
;;                                             flags/positionals; `names` selects
;;                                             it, `id` (a symbol) is dispatched on
;;   (make-cli description specs)          -> a cli spec, program auto-inferred
;;   (parse-cli cli args)                  -> parses an explicit args list;
;;                                             a usage error raises (cli-error?)
;;   (parse-cli-or-exit cli args)          -> the same, but a usage error prints
;;                                             the usage line and "PROG: error:
;;                                             MESSAGE" on stderr and exits 2
;;   (parse-command-or-exit cli args)      -> the same for a cli whose command
;;                                             is required: none, or an unknown
;;                                             one, is a usage error
;;   (cli description specs)               -> make-cli + parse-cli-or-exit
;;                                             against the live process's args
;;   (cli-fail cli message)                -> a usage error of the script's own
;;                                             (an invalid combination...): the
;;                                             same output, exit 2
;;   (cli-error? e) / (cli-error-message e) -> recognize a usage error
;;   (cli-usage cli)                        -> the generated usage string
;;   (cli-flag? opts id) / (cli-get opts id) -> read a parsed value by id
;;   (cli-command opts)                    -> the selected subcommand's id, or #f
;;
;; `specs` is a mixed list of `flag`, `positional`, and `command` declarations.
;; Flags are matched by name anywhere in the args (`--name value` or
;; `--name=value`); the remaining (non-`-`-prefixed) args fill the positionals
;; in declaration order. After `--` every arg is positional. A missing REQUIRED
;; positional or 'required flag, an extra arg past the last declared positional,
;; a value outside 'choices, an unknown flag or a value that does not parse as
;; its type is a usage error. Names are matched exactly (no prefixes). A
;; negative number ("-3", "-0.5") is an argument, not an option, unless some
;; flag's name looks like one; any other value that starts with "-" must be
;; given as --name=-x. Numbers are decimal: "#x7" or "14/2" is no integer.
;;
;; When a cli declares `command`s, parse-cli treats the first arg (after any
;; global flags) as a subcommand
;; selector: it parses the rest against that command's own flags/positionals and
;; `cli-command` reports which was chosen. Flags declared beside the commands
;; are global: they come before the command and are read into the same result;
;; a leading -h/--help prints the cli's
;; help (its commands) and exits 0. A leading arg matching no command (or
;; no args) yields `cli-command` => #f and consumes nothing — the caller takes its
;; own default action from the raw args. This is the way to relate flags to one
;; another and describe a multi-mode CLI in a single parse-cli call, e.g.:
;;
;;   (define spec
;;     (make-cli "my tool"
;;       (list (command 'build "build" "Build it"
;;                      (flag "release" "--release" "optimized")
;;                      (positional "target" "what to build"))
;;             (command 'clean "clean" "Remove build output"))))
;;   (case (cli-command (parse-cli spec (cdr (command-line))))
;;     ((build) ...) ((clean) ...) (else ...default...))
;;
;; `program` (used in the usage header) is inferred as the second element of
;; (command-line) — the script's own path, per how `creme <script>
;; [args...]` populates it (see src/main.cr/src/creme/modules/process.cr).
;; This assumes the standard "creme SCRIPT [args...]" invocation `cli`/
;; `make-cli` are meant for; a script piped in over stdin (no script-path
;; argument at all) has no such element to infer from.
;;
;; Not auto-imported anywhere — every script that wants any of this must
;; (import (creme cli)) explicitly, same as any other file-based library.
;; ===========================================================================

(define-library (creme cli)
  (export flag positional command
          make-cli parse-cli parse-cli-or-exit parse-command-or-exit cli cli-usage cli-command-lines cli-flag? cli-get cli-command
          cli-fail cli-error? cli-error-message)
  (import (scheme base) (scheme cxr) (scheme write) (scheme process-context)
          (creme string) (only (creme extra) any))
  (begin
    (define-record-type <cli-flag>
      (make-flag-raw id names type default help required repeat choices metavar)
      flag-spec?
      (id flag-id)
      (names flag-names)
      (type flag-type)
      (default flag-default)
      (help flag-help)
      (required flag-required)
      (repeat flag-repeat)
      (choices flag-choices)
      (metavar flag-metavar))

    (define-record-type <cli-positional>
      (make-positional-raw id help required nargs choices type)
      positional-spec?
      (id positional-id)
      (help positional-help)
      (required positional-required)
      (nargs positional-nargs)
      (choices positional-choices)
      (type positional-type))

    ;; trailing 'key value options of flag and positional
    (define (spec-options who rest known)
      (let loop ((rest rest) (out '()))
        (cond ((null? rest) out)
              ((and (symbol? (car rest)) (memq (car rest) known) (pair? (cdr rest)))
               (loop (cddr rest) (cons (cons (car rest) (cadr rest)) out)))
              (else (error (string-append "cli: " who ": unknown option") (car rest))))))

    (define (option-of opts key default)
      (let ((e (assq key opts))) (if e (cdr e) default)))

    ;; (positional id help [required?] ['nargs '+|'*] ['choices list]
    ;; ['type 'integer|'float|'string]) — a positional argument; id doubles as
    ;; its key (cli-get) and its <name> in the usage line. Required by default
    ;; ('nargs '* makes it optional).
    (define (positional id help . rest)
      (let* ((required (if (and (pair? rest) (boolean? (car rest))) (car rest) 'unset))
             (opts (spec-options "positional" (if (boolean? required) (cdr rest) rest) '(nargs choices type)))
             (nargs (option-of opts 'nargs #f))
             (type (option-of opts 'type 'string)))
        (unless (memv nargs '(#f + *)) (error "cli: positional: 'nargs is '+ or '*" nargs))
        (unless (memq type '(string integer float)) (error "cli: positional: 'type is 'string, 'integer or 'float" type))
        (make-positional-raw id help (if (boolean? required) required (not (eq? nargs '*)))
                             nargs (option-of opts 'choices #f) type)))

    (define-record-type <cli-command>
      (make-command-raw id names help flags positionals)
      command-spec?
      (id command-id)
      (names command-names)
      (help command-help)
      (flags command-flags)
      (positionals command-positionals))

    ;; (command id names help spec ...) — a subcommand selected when the FIRST
    ;; argument equals any of `names` (a string or list of strings). `id` (a
    ;; symbol) is what cli-command reports for dispatch; `spec ...` are this
    ;; command's own flags and positionals, parsed against the args after the
    ;; selecting token. Group related flags this way rather than spreading them
    ;; across several parse-cli calls.
    (define (command id names help . specs)
      (let loop ((specs specs) (flags '()) (poss '()))
        (cond
          ((null? specs)
           (make-command-raw id (if (pair? names) names (list names)) help
                             (reverse flags) (reverse poss)))
          ((flag-spec? (car specs)) (loop (cdr specs) (cons (car specs) flags) poss))
          ((positional-spec? (car specs)) (loop (cdr specs) flags (cons (car specs) poss)))
          (else (error "cli: bad command spec" (car specs))))))

    (define-record-type <cli>
      (make-cli-raw program description flags positionals commands)
      cli?
      (program cli-program)
      (description cli-description)
      (flags cli-flags)
      (positionals cli-positionals)
      (commands cli-commands))

    (define (default-for-type type)
      (case type
        ((string) "")
        ((integer) 0)
        ((float) 0.0)
        (else #f)))

    (define flag-types '(boolean string integer float))
    (define flag-keys '(required repeat choices metavar))

    ;; (flag id names help [type [default]] ['key value ...]) — id/help are
    ;; strings; names is a string or list of strings; type (default 'boolean)
    ;; is one of 'boolean/'string/'integer/'float; default (if omitted) is #f
    ;; for 'boolean, '() for a 'repeat flag, or the type-appropriate
    ;; default-for-type otherwise. Options: 'required, 'repeat, 'choices,
    ;; 'metavar (see the header).
    (define (flag id names help . rest)
      (let* ((type (if (and (pair? rest) (memq (car rest) flag-types)) (car rest) 'boolean))
             (rest (if (and (pair? rest) (memq (car rest) flag-types)) (cdr rest) rest))
             (given-default? (and (pair? rest) (not (and (symbol? (car rest)) (memq (car rest) flag-keys)))))
             (opts (spec-options "flag" (if given-default? (cdr rest) rest) flag-keys))
             (repeat (option-of opts 'repeat #f)))
        (when (and (eq? type 'boolean) (or repeat (option-of opts 'required #f) (option-of opts 'choices #f)))
          (error "cli: flag: 'required, 'repeat and 'choices need a value type" id))
        (make-flag-raw id (if (pair? names) names (list names)) type
                       (cond (given-default? (car rest)) (repeat '()) (else (default-for-type type)))
                       help (option-of opts 'required #f) repeat (option-of opts 'choices #f)
                       (option-of opts 'metavar #f))))

    ;; The script's own path, per how "creme SCRIPT [args...]" populates
    ;; (command-line) — see this file's header comment. Falls back to
    ;; whatever's actually there when a host other than the real CLI ran
    ;; this script (e.g. embedding Creme.run_file directly, as the spec
    ;; suite's integration tests do, or a REPL) and (command-line) doesn't
    ;; have a second element to match that assumption: the program name
    ;; alone if there's exactly one element, or a placeholder if there's
    ;; none at all.
    (define (inferred-program)
      (let ((cl (command-line)))
        (cond ((and (pair? cl) (pair? (cdr cl))) (cadr cl))
              ((pair? cl) (car cl))
              (else "script"))))

    ;; Splits a mixed spec list into its flag, positional, and command
    ;; declarations, preserving declaration order within each (positionals are
    ;; filled in that order). Avoids depending on a `filter`/`partition` import.
    (define (partition-specs specs)
      (let loop ((specs specs) (flags '()) (poss '()) (cmds '()))
        (cond
          ((null? specs) (list (reverse flags) (reverse poss) (reverse cmds)))
          ((flag-spec? (car specs)) (loop (cdr specs) (cons (car specs) flags) poss cmds))
          ((positional-spec? (car specs)) (loop (cdr specs) flags (cons (car specs) poss) cmds))
          ((command-spec? (car specs)) (loop (cdr specs) flags poss (cons (car specs) cmds)))
          (else (error "cli: not a flag/positional/command spec" (car specs))))))

    (define (build-cli program description specs)
      (let ((parts (partition-specs specs)))
        (make-cli-raw program description (car parts) (cadr parts) (caddr parts))))

    ;; (make-cli description specs) infers the program name from (command-line);
    ;; (make-cli program description specs) sets it explicitly -- use the latter
    ;; for a standalone binary whose command-line's second element is an argument,
    ;; not a script path (so usage reads "<program> <command>", not the arg).
    (define make-cli
      (case-lambda
        ((description specs) (build-cli (inferred-program) description specs))
        ((program description specs) (build-cli program description specs))))

    (define (find-flag-in flags name)
      (let loop ((fs flags))
        (cond ((null? fs) #f)
              ((member name (flag-names (car fs))) (car fs))
              (else (loop (cdr fs))))))

    (define (find-command cli tok)
      (let loop ((cs (cli-commands cli)))
        (cond ((null? cs) #f)
              ((member tok (command-names (car cs))) (car cs))
              (else (loop (cdr cs))))))

    ;; A usage error is an error object with the message "cli: MESSAGE" and no
    ;; irritants, so that a host that prints uncaught errors (icecreme) shows
    ;; just that line. The errors about a malformed spec always carry the
    ;; offending value as an irritant, which keeps them apart.
    (define (usage-error message)
      (error (string-append "cli: " message)))

    (define (cli-error? e)
      (and (error-object? e)
           (null? (error-object-irritants e))
           (string? (error-object-message e))
           (string-prefix? (error-object-message e) "cli: ")))

    (define (cli-error-message e)
      (let ((m (error-object-message e))) (substring m 5 (string-length m))))

    ;; only decimal numerals: string->number would also read "#x7", "14/2" or "1e3" as an integer
    (define (made-of? text allowed)
      (let loop ((i 0))
        (or (= i (string-length text))
            (and (string-index-of allowed (string (string-ref text i))) (loop (+ i 1))))))
    (define (unsigned text)
      (if (and (> (string-length text) 0) (memv (string-ref text 0) '(#\+ #\-))) (substring text 1 (string-length text)) text))

    (define (coerce value type who)
      (case type
        ((integer)
         (let* ((digits (unsigned value))
                (n (and (> (string-length digits) 0) (made-of? digits "0123456789") (string->number value))))
           (if (exact-integer? n) n (usage-error (string-append who ": expected an integer, got " value)))))
        ((float)
         (let ((n (and (made-of? (unsigned value) "0123456789.eE+-") (string->number value))))
           (if (real? n) (inexact n) (usage-error (string-append who ": expected a number, got " value)))))
        (else value)))

    (define (check-choice value choices who)
      (when (and choices (not (member value choices)))
        (let ((near (closest-matches value choices 1)))
          (usage-error (string-append who ": " value " is not one of " (string-join choices ", ")
                                      (if (pair? near) (string-append " (did you mean " (car near) "?)") "")))))
      value)

    ;; Splits "--name=value" into ("--name" . "value"); anything without an
    ;; "=" splits into (arg . #f).
    (define (split-eq arg)
      (let ((i (string-index-of arg "=")))
        (if i
            (cons (substring arg 0 i) (substring arg (+ i 1) (string-length arg)))
            (cons arg #f))))

    (define (looks-like-flag? name)
      (and (> (string-length name) 1) (char=? (string-ref name 0) #\-)))

    ;; "-3", "-2.5", "-.5": a negative number, which is an argument, not an
    ;; option, unless some flag's name looks like one (argparse's rule)
    (define (negative-number? text)
      (and (> (string-length text) 1) (char=? (string-ref text 0) #\-)
           (let ((c (string-ref text 1))) (or (char<=? #\0 c #\9) (char=? c #\.)))
           (real? (string->number text))))

    ;; Core parse: `args` against an explicit flag+positional set. `usage` is a
    ;; thunk producing the help text shown for -h/--help. Flags are matched by
    ;; name anywhere before a `--`; the remaining args fill `positionals` in
    ;; order. Returns a string-keyed alist; a usage error raises (cli-error?).
    (define (parse-specs flags positionals usage args)
      (define numbers-are-arguments?
        (not (any (lambda (f) (any negative-number? (flag-names f))) flags)))
      (let loop ((args args)
                 (options? #t)
                 (pos-specs positionals)
                 (given '())
                 (result (append
                          (map (lambda (f) (cons (flag-id f) (flag-default f))) flags)
                          (map (lambda (p) (cons (positional-id p) (if (positional-nargs p) '() #f))) positionals))))
        (if (null? args)
            (finish-parse flags positionals given result)
            (let* ((split (if options? (split-eq (car args)) (cons (car args) #f)))
                   (name (car split))
                   (inline-value (cdr split))
                   (f (and options? (find-flag-in flags name))))
              (cond
                ((and options? (string=? (car args) "--"))
                 (loop (cdr args) #f pos-specs given result))
                ((and options? (or (string=? name "-h") (string=? name "--help")))
                 (when inline-value (usage-error (string-append name ": takes no value")))
                 (display (usage)) (newline) (exit 0))
                (f
                 (if (eq? (flag-type f) 'boolean)
                     (begin
                       (when inline-value (usage-error (string-append name ": takes no value")))
                       (loop (cdr args) options? pos-specs given (set-value result (flag-id f) #t)))
                     (let* ((rest (cdr args))
                            (raw (or inline-value
                                     (if (or (null? rest)
                                             (and (looks-like-flag? (car rest))
                                                  (not (and numbers-are-arguments? (negative-number? (car rest))))))
                                         (usage-error (string-append name ": missing value"))
                                         (car rest))))
                            (rest2 (if (or inline-value (null? rest)) rest (cdr rest)))
                            (value (begin (check-choice raw (flag-choices f) name)
                                          (coerce raw (flag-type f) name))))
                       (loop rest2 options? pos-specs (cons (flag-id f) given)
                             (set-value result (flag-id f)
                                        (if (flag-repeat f)
                                            (append (cdr (assoc (flag-id f) result string=?)) (list value))
                                            value))))))
                ((and options? (looks-like-flag? name) (not (and numbers-are-arguments? (negative-number? name))))
                 (let ((near (suggestion name (apply append (map flag-names flags)))))
                   (usage-error (string-append "unknown option " name
                                               (if (pair? near) (string-append " (did you mean " (car near) "?)") "")))))
                ((pair? pos-specs)
                 (let* ((p (car pos-specs))
                        (value (coerce (check-choice (car args) (positional-choices p) (positional-id p))
                                       (positional-type p) (positional-id p))))
                   (if (positional-nargs p)
                       (loop (cdr args) options? pos-specs given
                             (set-value result (positional-id p)
                                        (append (cdr (assoc (positional-id p) result string=?)) (list value))))
                       (loop (cdr args) options? (cdr pos-specs) given (set-value result (positional-id p) value)))))
                (else (usage-error (string-append "unexpected argument " (car args)))))))))

    ;; "did you mean": the first name the text abbreviates, else the most similar one
    (define (suggestion text names)
      (let loop ((ns names))
        (cond ((null? ns) (closest-matches text names 1))
              ((string-prefix? (car ns) text) (list (car ns)))
              (else (loop (cdr ns))))))

    (define (finish-parse flags positionals given result)
      (for-each
       (lambda (f)
         (when (and (flag-required f) (not (member (flag-id f) given)))
           (usage-error (string-append "missing required option " (car (flag-names f))))))
       flags)
      (for-each
       (lambda (p)
         (let ((v (cdr (assoc (positional-id p) result string=?))))
           (when (and (positional-required p) (or (not v) (null? v)))
             (usage-error (string-append "missing required argument <" (positional-id p) ">")))))
       positionals)
      result)

    ;; (parse-cli cli args) -> a string-keyed alist.
    ;;   * Flat cli (only flags/positionals): the parsed values directly.
    ;;   * cli WITH commands: the FIRST arg selects a command; the result carries
    ;;     ("*command*" . id) plus that command's own parsed flags/positionals.
    ;;     A leading arg matching no command — or no args at all — yields
    ;;     ("*command*" . #f) and consumes nothing, leaving the caller to take
    ;;     its default action from the raw args (see cli-command).
    (define (parse-cli cli args)
      (if (null? (cli-commands cli))
          (parse-specs (cli-flags cli) (cli-positionals cli)
                       (lambda () (cli-usage cli)) args)
          (let-values (((before args) (split-global-flags cli args)))
            (let ((globals (parse-specs (cli-flags cli) '() (lambda () (cli-usage cli)) before)))
              (if (null? args)
                  (cons (cons "*command*" #f) globals)
                  (let ((c (find-command cli (car args))))
                    (when (and (not c) (member (car args) '("-h" "--help")))
                      (display (cli-usage cli)) (newline) (exit 0))
                    (if c
                        (cons (cons "*command*" (command-id c))
                              (append (parse-specs (command-flags c) (command-positionals c)
                                                   (lambda () (command-usage cli c)) (cdr args))
                                      globals))
                        (cons (cons "*command*" #f) globals))))))))

    (define (after-global-flags cli args)
      (if (pair? (cli-commands cli))
          (let-values (((before rest) (split-global-flags cli args))) rest)
          args))

    ;; A cli with commands takes its own flags (global ones) before the command:
    ;; (values those-args the-rest), the rest starting at the first arg that is
    ;; not one of them (or a value of one).
    (define (split-global-flags cli args)
      (let loop ((args args) (before '()))
        (let* ((name (and (pair? args) (car (split-eq (car args)))))
               (f (and name (find-flag-in (cli-flags cli) name))))
          (cond ((not f) (values (reverse before) args))
                ((or (eq? (flag-type f) 'boolean) (cdr (split-eq (car args))) (null? (cdr args)))
                 (loop (cdr args) (cons (car args) before)))
                (else (loop (cddr args) (cons (cadr args) (cons (car args) before))))))))

    ;; The selected command's id (a symbol), or #f when the cli has no commands
    ;; or the leading arg matched none.
    (define (cli-command opts)
      (let ((e (assoc "*command*" opts string=?))) (and e (cdr e))))

    (define (set-value alist id value)
      (map (lambda (entry) (if (string=? (car entry) id) (cons id value) entry)) alist))

    ;; Everything after the program name and the script's own path — safe
    ;; even when (command-line) doesn't have both (see inferred-program's
    ;; own doc comment for when that happens).
    (define (script-args)
      (let ((cl (command-line)))
        (if (and (pair? cl) (pair? (cdr cl))) (cddr cl) '())))

    ;; The cli's usage line, or the selected command's when args select one.
    (define (usage-line-for cli args)
      (let* ((rest (after-global-flags cli args))
             (c (and (pair? (cli-commands cli)) (pair? rest) (find-command cli (car rest)))))
        (if c
            (let ((prog (command-prog cli c)))
              (values prog (string-append "Usage: " prog " [options]" (positionals-suffix (command-positionals c)))))
            (values (cli-program cli)
                    (if (pair? (cli-commands cli))
                        (string-append "Usage: " (cli-program cli) (if (pair? (cli-flags cli)) " [options]" "")
                                       " <command> [options]")
                        (string-append "Usage: " (cli-program cli) " [options]"
                                       (positionals-suffix (cli-positionals cli))))))))

    (define (fail-with prog line message)
      (let ((err (current-error-port)))
        (display line err) (newline err)
        (display prog err) (display ": error: " err) (display message err) (newline err)
        (exit 2)))

    ;; (parse-cli-or-exit cli args) -> parse-cli's result; a usage error prints
    ;; the usage line and "PROG: error: MESSAGE" on stderr and exits 2.
    (define (parse-cli-or-exit cli args)
      (guard (e ((cli-error? e)
                 (let-values (((prog line) (usage-line-for cli args)))
                   (fail-with prog line (cli-error-message e)))))
        (parse-cli cli args)))

    ;; (parse-command-or-exit cli args) -> parse-cli-or-exit's result for a cli
    ;; whose command is required: no command, or one it does not know, is a
    ;; usage error naming the commands.
    (define (parse-command-or-exit cli args)
      (let ((opts (parse-cli-or-exit cli args))
            (rest (after-global-flags cli args)))
        (unless (cli-command opts)
          (let ((names (string-join (map (lambda (c) (car (command-names c))) (cli-commands cli)) ", ")))
            (cli-fail cli (cond ((null? rest) (string-append "a command is required (" names ")"))
                                ((looks-like-flag? (car rest)) (string-append "unknown option " (car rest)))
                                (else (string-append "unknown command " (car rest) " (" names ")"))))))
        opts))

    ;; (cli-fail cli message [opts]) -> the script's own usage error, as
    ;; parse-cli-or-exit reports one (opts: parse-cli's result, to show the
    ;; selected command's usage line).
    (define (cli-fail cli message . opts)
      (let* ((id (and (pair? opts) (cli-command (car opts))))
             (c (and id (let loop ((cs (cli-commands cli)))
                          (cond ((null? cs) #f) ((eq? (command-id (car cs)) id) (car cs)) (else (loop (cdr cs))))))))
        (let-values (((prog line) (usage-line-for cli (if c (list (car (command-names c))) '()))))
          (fail-with prog line message))))

    ;; (cli description flags) -> make-cli + parse-cli-or-exit against the
    ;; live process's own command-line (everything after the program name and
    ;; the script's own path).
    (define (cli description flags)
      (parse-cli-or-exit (make-cli description flags) (script-args)))

    ;; "  LEFT                  HELP", the help filled to 80 columns; a LEFT
    ;; wider than its column puts the help on the lines below it.
    (define help-column 24)
    (define (help-entry left help)
      (let* ((indent (make-string help-column #\space))
             (lines (if (string=? help "") '() (string-wrap help (- 80 help-column))))
             (head (string-append "  " left)))
        (string-append
         (cond ((null? lines) (string-append head "\n"))
               ((< (string-length head) (- help-column 1))
                (string-append (string-pad-right head help-column " ") (car lines) "\n"))
               (else (string-append head "\n" indent (car lines) "\n")))
         (apply string-append
                (map (lambda (l) (string-append indent l "\n")) (if (pair? lines) (cdr lines) '()))))))

    (define (flag-metavar-text f)
      (cond ((eq? (flag-type f) 'boolean) "")
            ((flag-metavar f) (string-append " " (flag-metavar f)))
            ((flag-choices f) (string-append " {" (string-join (flag-choices f) ",") "}"))
            (else (string-append " " (string-upcase (flag-id f))))))

    (define (flag-usage-line f)
      (help-entry (string-append (string-join (flag-names f) ", ") (flag-metavar-text f))
                  (string-append
                   (flag-help f)
                   (if (flag-required f) " (required)" "")
                   (if (flag-repeat f) " (repeatable)" "")
                   ;; Show a "(default: ...)" note only for a typed flag whose
                   ;; default is a real, non-type-default value. A #f default on
                   ;; a typed flag means "unset" -- no note (and never coerce #f
                   ;; through number->string).
                   (if (and (not (eq? (flag-type f) 'boolean))
                            (not (flag-repeat f))
                            (flag-default f)
                            (not (equal? (flag-default f) (default-for-type (flag-type f)))))
                       (string-append " (default: " (to-display-string (flag-default f)) ")")
                       ""))))

    (define (to-display-string v)
      (cond ((string? v) v)
            ((number? v) (number->string v))
            (else (if v "true" "false"))))

    ;; (cli-usage cli) -> the generated usage string (program + description,
    ;; a "Usage: ..." line, then one line per declared flag plus -h/--help).
    (define (positional-usage-line p)
      (help-entry (positional-id p)
                  (string-append (positional-help p)
                                 (if (positional-choices p)
                                     (string-append " (one of: " (string-join (positional-choices p) ", ") ")")
                                     "")
                                 (if (positional-required p) "" " (optional)"))))

    (define (positional-text p)
      (let ((name (string-append "<" (positional-id p) ">" (if (positional-nargs p) "..." ""))))
        (if (positional-required p) name (string-append "[" name "]"))))

    (define (positionals-suffix positionals)
      (apply string-append (map (lambda (p) (string-append " " (positional-text p))) positionals)))

    ;; The "Arguments:" + "Options:" body shared by a flat cli's usage and a
    ;; single command's usage.
    (define (specs-usage positionals flags)
      (string-append
       (if (null? positionals)
           ""
           (string-append
            "Arguments:\n"
            (apply string-append (map positional-usage-line positionals))
            "\n"))
       "Options:\n"
       (apply string-append (map flag-usage-line flags))
       (help-entry "-h, --help" "Show this help message")))

    (define (command-usage-line c)
      (help-entry (string-join (command-names c) ", ") (command-help c)))

    ;; The formatted one-line-per-command listing (each command's names + help),
    ;; with no surrounding header -- for a host that embeds the command list in
    ;; its own richer help text (cli-usage does the standard full framing).
    (define (cli-command-lines cli)
      (apply string-append (map command-usage-line (cli-commands cli))))

    ;; Usage for a single subcommand (its own flags/positionals). `prog` is the
    ;; "<program> <command>" invocation, collapsed to just the command name when
    ;; the inferred program IS the command token (e.g. a VM whose command-line's
    ;; second element is the subcommand itself, not a script path).
    (define (command-prog cli c)
      (let ((cname (car (command-names c))))
        (if (string=? (cli-program cli) cname) cname (string-append (cli-program cli) " " cname))))

    (define (command-usage cli c)
      (let* ((prog (command-prog cli c)))
        (string-append
         prog " - " (command-help c) "\n\n"
         "Usage: " prog " [options]"
         (positionals-suffix (command-positionals c)) "\n\n"
         (specs-usage (command-positionals c) (command-flags c)))))

    ;; (cli-usage cli) -> the generated usage string: a command listing when the
    ;; cli has subcommands, otherwise the flat program + flags/positionals usage.
    (define (cli-usage cli)
      (if (pair? (cli-commands cli))
          (string-append
           (cli-program cli) " - " (cli-description cli) "\n\n"
           "Usage: " (cli-program cli) (if (pair? (cli-flags cli)) " [options]" "") " <command> [options]\n\n"
           "Commands:\n"
           (apply string-append (map command-usage-line (cli-commands cli)))
           (if (pair? (cli-flags cli))
               (string-append "\nOptions (before the command):\n" (apply string-append (map flag-usage-line (cli-flags cli))))
               "")
           (help-entry "-h, --help" "Show this help message"))
          (string-append
           (cli-program cli) " - " (cli-description cli) "\n\n"
           "Usage: " (cli-program cli) " [options]"
           (positionals-suffix (cli-positionals cli)) "\n\n"
           (specs-usage (cli-positionals cli) (cli-flags cli)))))

    ;; A boolean flag's value (or any flag's truthiness) by id; #f if the id
    ;; isn't present (e.g. it belongs to a command that wasn't selected).
    (define (cli-flag? opts id)
      (let ((e (assoc id opts string=?))) (and e (cdr e))))

    ;; Any flag's/positional's parsed value by id; #f if the id isn't present.
    (define (cli-get opts id)
      (let ((e (assoc id opts string=?))) (and e (cdr e))))))
