;; ===========================================================================
;; (creme html): a Hiccup-style HTML5 builder, plus a table style
;;
;; File-based library (resolved via library_search_path, same mechanism
;; (creme sxql)/(creme extra) use) rather than compiled into the interpreter
;; binary, since every export here is expressible in plain R7RS with no
;; opaque foreign object, stateful handle, or third-party Crystal library
;; involved — see modules/creme/extra.sld's own header comment for the same
;; rationale.
;;
;; A page is plain nested list data (a "node"), not a sequence of imperative
;; calls — closer to Clojure's Hiccup or Racket's x-expressions than to a
;; Crystal-style block DSL. This fits R7RS far better: no macro-hygiene
;; concerns (this project's syntax-rules is unhygienic), and building a page
;; is just ordinary list-building — map/quasiquote/if all work directly,
;; with no special sub-DSL to learn.
;;
;; node grammar:
;;   string                 -> HTML-escaped text
;;   number                 -> number->string, then escaped text
;;   #f                     -> nothing (so (and condition node) can be a child)
;;   '()                    -> nothing
;;   (raw string ...)       -> unescaped, concatenated verbatim (e.g. inline
;;                             <script>/<style> bodies)
;;   (tag . rest)           -> an element, `tag` a symbol; if (car rest) is
;;                             (@ (name value) ...) that's the attrs block,
;;                             else attrs default to '(); remaining items are
;;                             child nodes
;;   (node node ...)        -> a fragment: car is NOT a symbol, so this is a
;;                             sequence of nodes spliced in place — what lets
;;                             (map row items) work directly as a run of
;;                             children, e.g. (ul (@ (class "x")) ,@(map ...))
;;
;; attrs is a list of two-element (name value) lists — name a symbol or
;; string, value a string/number (escaped and quoted), #t (bare boolean
;; attribute, e.g. disabled), or #f (attribute omitted entirely).
;;
;; Void elements (area base br col embed hr img input link meta param source
;; track wbr) render self-closing with no children; giving one child nodes
;; is an error.
;;
;;   (html-escape s)                 -> s, HTML-escaped
;;   (html-render port node)         -> writes node's rendering into port
;;   (html->string node)             -> renders node against a fresh string
;;                                      port, returns the accumulated string
;;   (html! node)                    -> a defmacro, same contract as
;;                                      html->string but folds every part of
;;                                      `node` that's free of ,expr/,@expr
;;                                      into a plain string literal AT
;;                                      MACRO-EXPANSION TIME, leaving only
;;                                      the genuinely dynamic seams to
;;                                      render at runtime — use it wherever
;;                                      the node tree is written directly as
;;                                      a literal (quasiquoted) template at
;;                                      the call site, exactly like
;;                                      html->string is used today. Any
;;                                      script calling html! must itself
;;                                      (import (creme html)) directly (not
;;                                      just transitively via some other
;;                                      library) — a defmacro transformer
;;                                      body always runs against this
;;                                      interpreter's single shared @global
;;                                      env, not its defining library's own
;;                                      env, so the helper procedures html!
;;                                      calls while expanding must already
;;                                      be there, exactly as (creme sxql)'s
;;                                      sxql-select! requires sxql-run to be
;;                                      visible at its own call sites too
;;   (html-write! port node)         -> a defmacro, the same folding as
;;                                      html! but writing directly into an
;;                                      already-open `port` instead of
;;                                      creating a fresh one — for a
;;                                      caller that already has a port to
;;                                      write into (e.g. streaming an HTTP
;;                                      response body via (creme mux),
;;                                      instead of building the whole page
;;                                      as one string first); returns
;;                                      unspecified, not a string. Same
;;                                      @global-visibility requirement as
;;                                      html!
;;   (html-document->string title css body) -> a full <!DOCTYPE html>
;;                                      document string; body is a node;
;;                                      css is either a plain string
;;                                      (embedded verbatim) or a (creme css)
;;                                      rule list (serialized via
;;                                      css->string first)
;;   (html-document-write! port title css body) -> the same document as
;;                                      html-document->string, written
;;                                      directly into `port` instead of
;;                                      built as a string first — an
;;                                      ordinary procedure (title/css/body
;;                                      are runtime values either way,
;;                                      nothing here is folded at
;;                                      compile time)
;;   (html-tag port name attrs body-thunk)   — low-level: <name attrs...>,
;;                                      (body-thunk), </name>
;;   (html-void-tag port name attrs)         — low-level: <name attrs...>,
;;                                      no children/close
;;   (html-text port s)                      — low-level: writes s, escaped
;;
;; The html-tag/html-void-tag/html-text trio is the same port-based
;; recursive-builder primitive layer as before: every fragment is written
;; exactly once directly into one shared port (open-output-string wraps a
;; real growable buffer), so building a large/deeply-nested document is
;; O(total output size), not O(n^2) the way repeated string-append would be.
;; html-render/html->string are just a node-walking layer on top that calls
;; these same primitives — html-tag/html-void-tag/html-text are still
;; exported for advanced use (mixing hand-written port code with a rendered
;; subtree).
;;
;; Example:
;;
;;   (html->string
;;    `(html
;;      (head (title "Report"))
;;      (body
;;       (h1 (@ (class "title")) "Hello")
;;       (ul (@ (class "list"))
;;           ,@(map (lambda (x) `(li ,x)) '("a" "b" "c")))
;;       (input (@ (type "text") (disabled #t)))
;;       (br))))
;;
;; html-style is a (creme table) style function (see modules/creme/table.sld's
;; header comment for the style-function protocol) built from the above
;; primitives, producing a real <table> with <thead>/<tbody>/<tfoot> wrapping
;; whichever sections are present and <th> cells for header rows (vs. <td>
;; for body/footer rows) — genuine semantic markup, not just a plain-text
;; table with HTML tags glued on. This module has no code dependency on
;; (creme table) at all (html-style is just an ordinary procedure matching
;; that protocol by convention) — importing (creme table) too is only needed
;; to call table-style/table->string themselves:
;;
;;   (import (creme table) (creme html))
;;   (table->string rows aligns (table-style html-style 'header 1))
;;
;; Reading HTML text:
;;   (html-unescape s)                       — s with every character
;;                                      reference replaced as HTML5 reads
;;                                      them (the same answers as Python's
;;                                      html.unescape): named ones from the
;;                                      full table ((creme html-entities)),
;;                                      also the legacy names without ";"
;;                                      and the longest known name at the
;;                                      start of an unknown one ("&notit;"
;;                                      -> "\xac;it;"); &#n; and &#xh;, with the
;;                                      code points HTML5 replaces (&#150;
;;                                      -> "\x2013;") or drops; a surrogate or a
;;                                      number past #x10FFFF is U+FFFD.
;;                                      Anything else stays as it is.
;;   (html->text html ['skip tags] ['block tags])
;;                                    — the readable text of an HTML
;;                                      document or fragment, for mail
;;                                      bodies and web pages: text runs
;;                                      collapse to single spaces (<pre>
;;                                      keeps its lines), block tags start
;;                                      a new line, <p>, headings, lists,
;;                                      tables and quotes stand apart by one
;;                                      blank line, <br> breaks the line,
;;                                      table cells are spaced, references
;;                                      are unescaped. The content of the
;;                                      'skip tags is left out (default:
;;                                      head script style title template
;;                                      noscript); 'block replaces the list
;;                                      of line-breaking tags. Comments,
;;                                      <!...> and <?...> are dropped; an
;;                                      unfinished tag at the end too. Not
;;                                      an HTML5 parser: no tree, no
;;                                      implied end tags beyond <body>
;;                                      closing <head>.
;;   (text->html text)               — plain text as a simple mail body:
;;                                      "<div><p>...</p>\n<p>...</p></div>",
;;                                      paragraphs at blank lines, line
;;                                      breaks as "<br>\n", & < > escaped,
;;                                      http(s) URLs linked (a trailing
;;                                      . , ; : ) stays outside the link).
;;
;; Not auto-imported anywhere — every script that wants any of this must
;; (import (creme html)) explicitly, same as any other file-based library.
;; ===========================================================================

(define-library (creme html)
  (export html-document->string html-document-write! html-escape html-fold html-merge-pieces
          html-pieces->body html-render html-style html->string html-tag html-text html-void-tag
          html! html-write! write-dynamic-attr html-unescape html->text text->html)
  (import (scheme base) (scheme write) (scheme char) (creme string) (creme css) (creme regex) (creme html-entities))
  (begin
    (define html-escape-table
      (list (cons #\& "&amp;") (cons #\< "&lt;") (cons #\> "&gt;") (cons #\" "&quot;") (cons #\' "&#39;")))

    ;; HTML-escaping for arbitrary text, safe to embed as either element
    ;; content (& < >) or an attribute value (" '), matching what standard
    ;; escapers do (e.g. Ruby's CGI.escapeHTML, Python's html.escape).
    ;; string-translate ((creme string), a native Crystal builtin) finds
    ;; and substitutes all five special characters in a single native pass
    ;; over s — replacing the previous 5-chained-string-replace
    ;; implementation, which rescanned/reallocated the whole string 5
    ;; times. (A hand-written Scheme char-by-char loop was tried in
    ;; between and measured SLOWER than the 5-chain despite being
    ;; algorithmically a single pass: each loop iteration runs through
    ;; this interpreter's own bytecode dispatch, and that per-character
    ;; interpretation overhead dwarfs the native string-copying cost the
    ;; 5-chain was paying — a single *native* pass, not a single
    ;; *interpreted* pass, is what actually wins here.)
    (define (html-escape s)
      (string-translate s html-escape-table))

    ;; ---- character references ---------------------------------------------

    (define charref-rx (regexp "&(?:#[0-9]+;?|#[xX][0-9a-fA-F]+;?|[^\t\n\x0c; <&#;]{1,32};?)"))

    ;; ref: a reference without its "&"
    (define (charref-text ref)
      (if (char=? (string-ref ref 0) #\#)
          (let* ((hex (and (> (string-length ref) 1) (memv (string-ref ref 1) '(#\x #\X))))
                 (digits (regexp-replace (regexp ";\\z") "" (substring ref (if hex 2 1) (string-length ref))))
                 (num (string->number digits (if hex 16 10))))
            (cond ((html-charref-replacement num))
                  ((or (<= #xD800 num #xDFFF) (> num #x10FFFF)) (string (integer->char #xFFFD)))
                  ((html-charref-dropped? num) "")
                  (else (string (integer->char num)))))
          (or (html-entity ref)
              ;; the longest known name at the start, as for "&notit;"
              (let loop ((end (- (string-length ref) 1)))
                (if (<= end 1)
                    (string-append "&" ref)
                    (let ((text (html-entity (substring ref 0 end))))
                      (if text
                          (string-append text (substring ref end (string-length ref)))
                          (loop (- end 1)))))))))

    (define (html-unescape s)
      (if (not (string-contains? s "&"))
          s
          (let ((out (open-output-string)))
            (let loop ((start 0))
              (let ((m (regexp-match-positions charref-rx s start)))
                (if m
                    (begin
                      (write-string (substring s start (caar m)) out)
                      (write-string (charref-text (substring s (+ (caar m) 1) (cdar m))) out)
                      (loop (cdar m)))
                    (begin
                      (write-string (substring s start (string-length s)) out)
                      (get-output-string out))))))))

    ;; ---- port-based builders ----------------------------------------------

    ;; attrs is a list of (name value) two-element lists; value #t writes a
    ;; bare boolean attribute (no ="..."), #f omits the attribute entirely.
    (define (write-attrs port attrs)
      (if (pair? attrs)
          (let* ((entry (car attrs))
                 (name (attr-name->string (car entry)))
                 (value (cadr entry)))
            (cond
             ((eq? value #f) #t)
             ((eq? value #t)
              (write-string " " port)
              (write-string name port))
             (else
              (write-string " " port)
              (write-string name port)
              (write-string "=\"" port)
              (write-string (html-escape (attr-value->string value)) port)
              (write-string "\"" port)))
            (write-attrs port (cdr attrs)))))

    (define (attr-name->string name)
      (if (symbol? name) (symbol->string name) name))

    (define (attr-value->string value)
      (if (string? value) value (number->string value)))

    ;; Writes one dynamic attribute directly (no attrs list ever built): #f
    ;; omits it, #t writes a bare boolean attribute, anything else writes
    ;; name="escaped-value". Used by html!'s/html-write!'s expansion for a
    ;; node's dynamic attrs entries, one call per entry — see the
    ;; compile-time template folding section below.
    (define (write-dynamic-attr port name value)
      (cond
       ((eq? value #f) #t)
       ((eq? value #t) (write-string " " port) (write-string name port))
       (else
        (write-string " " port)
        (write-string name port)
        (write-string "=\"" port)
        (write-string (html-escape (attr-value->string value)) port)
        (write-string "\"" port))))

    (define (write-open-tag port name attrs)
      (write-string "<" port)
      (write-string name port)
      (write-attrs port attrs)
      (write-string ">" port))

    ;; (html-tag port name attrs body-thunk) -> writes <name attrs...>, calls
    ;; (body-thunk) — expected to write its own content (text and/or nested
    ;; html-tag/html-void-tag/html-text calls) into this SAME port — then
    ;; writes </name>. The core recursive-builder primitive: no matter how
    ;; deep body-thunk's own nesting goes, every fragment is written exactly
    ;; once, directly into the one port shared by the whole call tree.
    (define (html-tag port name attrs body-thunk)
      (write-open-tag port name attrs)
      (body-thunk)
      (write-string "</" port)
      (write-string name port)
      (write-string ">" port))

    ;; (html-void-tag port name attrs) -> a self-closing/void element (meta,
    ;; br, hr, link, ...): <name attrs...>, no children, no closing tag.
    (define (html-void-tag port name attrs)
      (write-open-tag port name attrs))

    ;; (html-text port s) -> writes `s`, HTML-escaped, directly to `port`.
    (define (html-text port s)
      (write-string (html-escape s) port))

    ;; ---- node-walking renderer ---------------------------------------------

    (define void-elements
      '("area" "base" "br" "col" "embed" "hr" "img" "input" "link" "meta"
        "param" "source" "track" "wbr"))

    (define (void-element? name)
      (member name void-elements))

    (define (attrs-block? node)
      (and (pair? node) (eq? (car node) '@)))

    (define (render-children port children)
      (for-each (lambda (child) (html-render port child)) children))

    ;; (html-render port node) -> writes node's rendering directly into
    ;; `port`, recursing through the node grammar documented above.
    (define (html-render port node)
      (cond
       ((eq? node #f) #t)
       ((null? node) #t)
       ((string? node) (html-text port node))
       ((number? node) (html-text port (number->string node)))
       ((and (pair? node) (eq? (car node) 'raw))
        (write-string (apply string-append (cdr node)) port))
       ((and (pair? node) (symbol? (car node)))
        (let* ((name (symbol->string (car node)))
               (rest (cdr node))
               (has-attrs (and (pair? rest) (attrs-block? (car rest))))
               (attrs (if has-attrs (cdar rest) '()))
               (children (if has-attrs (cdr rest) rest)))
          (if (void-element? name)
              (begin
                (if (pair? children)
                    (error "html-render: void element cannot have children" name))
                (html-void-tag port name attrs))
              (html-tag port name attrs
                        (lambda () (render-children port children))))))
       ((pair? node) (render-children port node))
       (else (error "html-render: invalid node" node))))

    ;; (html->string node) -> renders node against a fresh string port,
    ;; returns the accumulated string.
    (define (html->string node)
      (let ((port (open-output-string)))
        (html-render port node)
        (get-output-string port)))

    ;; ---- compile-time template folding (html!) -----------------------------
    ;;
    ;; `html-fold` mirrors `html-render`'s own grammar dispatch exactly, but
    ;; at macro-expansion time and over raw, unevaluated syntax rather than
    ;; runtime data. It returns a list of "pieces", each either (lit . str)
    ;; — a precomputed string chunk — or (code . expr) — a runtime
    ;; expression that writes into the port itself when evaluated. Literal
    ;; syntax (no ,expr/,@expr anywhere inside) collapses to a single `lit`
    ;; piece by calling the real html-render directly on the raw syntax at
    ;; expansion time (valid because syntax free of variables is already
    ;; structurally identical to the data it would evaluate to).

    (define (html-unquote? form)
      (and (pair? form) (eq? (car form) 'unquote)))

    (define (html-unquote-splicing? form)
      (and (pair? form) (eq? (car form) 'unquote-splicing)))

    ;; #t iff a (raw ...) node's arguments are all directly foldable into
    ;; verbatim writes — each either a string literal or a plain (unquote
    ;; expr). Those are the shapes for which html-fold's raw branch below
    ;; can emit direct write-string calls instead of rebuilding the node and
    ;; dispatching through html-render at runtime. Anything else (a bare
    ;; symbol, a nested list, unquote-splicing) takes the safe html-render
    ;; fallback, so the fast path never changes behaviour for an odd shape.
    (define (html-raw-foldable? args)
      (and (pair? args)
           (let loop ((a args))
             (cond
              ((null? a) #t)
              ((html-unquote? (car a)) (loop (cdr a)))
              ((string? (car a)) (loop (cdr a)))
              (else #f)))))

    ;; #f the moment an (unquote ...)/(unquote-splicing ...) form is found
    ;; anywhere inside, recursively — #t otherwise (no nested-quasiquote
    ;; support: a documented limitation, consistent with this project's
    ;; already-unhygienic macro system; real templates don't nest backtick).
    (define (html-static? form)
      (cond
       ((html-unquote? form) #f)
       ((html-unquote-splicing? form) #f)
       ((pair? form) (and (html-static? (car form)) (html-static? (cdr form))))
       (else #t)))

    (define (html-render-to-string form)
      (let ((port (open-output-string)))
        (html-render port form)
        (get-output-string port)))

    ;; Merges consecutive (lit . str) pieces into one, so a run of static
    ;; children collapses to a single write-string call instead of many.
    (define (html-merge-pieces pieces)
      (cond
       ((null? pieces) '())
       ((null? (cdr pieces)) pieces)
       ((and (eq? (caar pieces) 'lit) (eq? (car (cadr pieces)) 'lit))
        (html-merge-pieces
         (cons (cons 'lit (string-append (cdar pieces) (cdr (cadr pieces)))) (cddr pieces))))
       (else (cons (car pieces) (html-merge-pieces (cdr pieces))))))

    (define (html-piece->stmt piece port-sym)
      (if (eq? (car piece) 'lit)
          (list 'write-string (cdr piece) port-sym)
          (cdr piece)))

    (define (html-pieces->body pieces port-sym)
      (map (lambda (p) (html-piece->stmt p port-sym)) pieces))

    ;; Attrs fold per ENTRY, not as one all-or-nothing block: a static
    ;; entry (name and value both known at expansion time) becomes one lit
    ;; chunk (the whole ` name="value"` fragment, pre-escaped); a dynamic
    ;; entry becomes one write-dynamic-attr call writing just that entry,
    ;; directly, at runtime — no attrs list is ever built (not even at
    ;; runtime) and no body-thunk closure is needed either, since the
    ;; open tag and children are now just more pieces in the same flat
    ;; sequence, unconditionally, for every node — dynamic attrs, dynamic
    ;; children, both, or neither.
    (define (html-attrs-splicing? attrs-form)
      (and attrs-form
           (let loop ((entries (cdr attrs-form)))
             (cond
              ((null? entries) #f)
              ((and (pair? (car entries)) (eq? (caar entries) 'unquote-splicing)) #t)
              (else (loop (cdr entries)))))))

    (define (html-unwrap-attr-value value)
      (cond
       ((html-unquote? value) (cadr value))
       ((html-unquote-splicing? value)
        (error "html!: unquote-splicing not supported as an attribute value" value))
       (else (list 'quote value))))

    (define (html-fold-attr-entry entry port-sym)
      (let* ((name-str (attr-name->string (car entry)))
             (value (cadr entry)))
        (if (html-static? value)
            (cond
             ((eq? value #f) '())
             ((eq? value #t) (list (cons 'lit (string-append " " name-str))))
             (else
              (list (cons 'lit
                          (string-append " " name-str "=\"" (html-escape (attr-value->string value)) "\"")))))
            (list (cons 'code
                        (list 'write-dynamic-attr port-sym name-str (html-unwrap-attr-value value)))))))

    (define (html-fold-attrs-pieces attrs-form port-sym)
      (if attrs-form
          (apply append (map (lambda (e) (html-fold-attr-entry e port-sym)) (cdr attrs-form)))
          '()))

    (define (html-fold-void-element tag-str attrs-form children port-sym)
      (if (pair? children)
          (error "html!: void element cannot have children" tag-str))
      (html-merge-pieces
       (append (list (cons 'lit (string-append "<" tag-str)))
               (html-fold-attrs-pieces attrs-form port-sym)
               (list (cons 'lit ">")))))

    (define (html-fold-container-element tag-str attrs-form children port-sym)
      (let ((child-pieces (html-merge-pieces
                            (apply append (map (lambda (c) (html-fold c port-sym)) children)))))
        (html-merge-pieces
         (append (list (cons 'lit (string-append "<" tag-str)))
                 (html-fold-attrs-pieces attrs-form port-sym)
                 (list (cons 'lit ">"))
                 child-pieces
                 (list (cons 'lit (string-append "</" tag-str ">")))))))

    (define (html-fold-element form port-sym)
      (let* ((tag-sym (car form))
             (tag-str (symbol->string tag-sym))
             (rest (cdr form))
             (has-attrs (and (pair? rest) (attrs-block? (car rest))))
             (attrs-form (if has-attrs (car rest) #f))
             (children (if has-attrs (cdr rest) rest)))
        (if (and has-attrs (html-attrs-splicing? attrs-form))
            ;; Rare/unsupported attrs shape (splicing a whole computed attrs
            ;; list): fall back to the plain runtime renderer for this one
            ;; node, by rebuilding the original quasiquote form around it —
            ;; always correct, just without folding for this node.
            (list (cons 'code (list 'html-render port-sym (list 'quasiquote form))))
            (if (void-element? tag-str)
                (html-fold-void-element tag-str attrs-form children port-sym)
                (html-fold-container-element tag-str attrs-form children port-sym)))))

    ;; (html-fold form port-sym) -> a list of pieces (see above), folding
    ;; `form` (raw macro-argument syntax, not evaluated data) recursively.
    (define (html-fold form port-sym)
      (cond
       ((html-static? form) (list (cons 'lit (html-render-to-string form))))
       ((html-unquote? form) (list (cons 'code (list 'html-render port-sym (cadr form)))))
       ((html-unquote-splicing? form) (list (cons 'code (list 'html-render port-sym (cadr form)))))
       ((and (pair? form) (eq? (car form) 'raw))
        ;; Dynamic raw content: fold each argument straight into a verbatim
        ;; write rather than rebuilding the node and dispatching through
        ;; html-render at runtime. `raw` writes its args verbatim (no
        ;; escaping), so a string-literal arg is a lit piece and an
        ;; ,expr arg is a direct (write-string expr port). This removes the
        ;; per-call quasiquote cons and html-render's own string-append copy
        ;; -- which matters when raw content is a large constant on a hot
        ;; path, e.g. an inline stylesheet spliced into every page as
        ;; (style (raw ,css)). Unusual shapes fall back to html-render.
        (if (html-raw-foldable? (cdr form))
            (html-merge-pieces
             (map (lambda (arg)
                    (if (html-unquote? arg)
                        (cons 'code (list 'write-string (cadr arg) port-sym))
                        (cons 'lit arg)))
                  (cdr form)))
            (list (cons 'code (list 'html-render port-sym (list 'quasiquote form))))))
       ((and (pair? form) (symbol? (car form)))
        (html-fold-element form port-sym))
       ((pair? form)
        ;; A fragment: a list of nodes with no tag wrapper, at least one
        ;; dynamic somewhere inside -- fold each element the same way a
        ;; container element folds its children.
        (html-merge-pieces (apply append (map (lambda (c) (html-fold c port-sym)) form))))
       (else (error "html-fold: unreachable" form))))

    ;; A fixed (not gensym'd) port variable name: defmacro transformer
    ;; bodies always run against the interpreter's single @global env (a
    ;; hard limitation of this project's defmacro, not library-scoped — see
    ;; the comment on html-fold's export above), so gensym would need
    ;; (creme introspection) imported at every html! call site too. Both
    ;; macro systems here are already unhygienic; an obscure fixed name
    ;; carries the same practical risk as any other unhygienic template
    ;; variable, documented rather than solved.
    (defmacro html! (template)
      (let* ((port-sym '%html-port%)
             (inner (if (and (pair? template) (eq? (car template) 'quasiquote))
                        (cadr template)
                        template))
             (pieces (html-merge-pieces (html-fold inner port-sym))))
        (if (and (pair? pieces) (null? (cdr pieces)) (eq? (caar pieces) 'lit))
            (cdar pieces)
            (list 'let (list (list port-sym (list 'open-output-string)))
                  (cons 'begin (html-pieces->body pieces port-sym))
                  (list 'get-output-string port-sym)))))

    ;; (html-write! port node) -> the same folding as html!, but writing
    ;; directly into an already-open `port` instead of creating a fresh
    ;; one; returns unspecified, not a string. `port` is bound once (via
    ;; the same fixed name html! uses) so an expression passed for it
    ;; isn't re-evaluated once per write.
    (defmacro html-write! (port template)
      (let* ((port-sym '%html-port%)
             (inner (if (and (pair? template) (eq? (car template) 'quasiquote))
                        (cadr template)
                        template))
             (pieces (html-merge-pieces (html-fold inner port-sym))))
        (list 'let (list (list port-sym port))
              (cons 'begin (html-pieces->body pieces port-sym)))))

    ;; (html-document->string title css body) -> a full <!DOCTYPE html>
    ;; document string: an escaped <title>, an inline <style> block holding
    ;; `css` verbatim (skipped if `css` is ""), and a <body> rendering `body`
    ;; (a node) — just one more render composition, not a separate mechanism
    ;; from the rest of this module.
    (define (html-document->string title css body)
      (let ((css-text (if (string? css) css (css->string css))))
        (html->string
         `((raw "<!DOCTYPE html>")
           (html
            (head
             (meta (@ (charset "utf-8")))
             (title ,title)
             ,(if (> (string-length css-text) 0) `(style (raw ,css-text)) #f))
            (body ,body))))))

    ;; (html-document-write! port title css body) -> the same document as
    ;; html-document->string, written directly into `port` instead of
    ;; built as a string first. An ordinary procedure, not a macro:
    ;; title/css/body are runtime values either way, so there's nothing
    ;; to fold at compile time here.
    (define (html-document-write! port title css body)
      (let ((css-text (if (string? css) css (css->string css))))
        (html-render
         port
         `((raw "<!DOCTYPE html>")
           (html
            (head
             (meta (@ (charset "utf-8")))
             (title ,title)
             ,(if (> (string-length css-text) 0) `(style (raw ,css-text)) #f))
            (body ,body))))))

    ;; ---- reading HTML as text --------------------------------------------------

    (define html-text-skip '("head" "script" "style" "title" "template" "noscript"))
    (define html-text-block
      '("address" "article" "aside" "blockquote" "br" "dd" "div" "dl" "dt" "fieldset" "figcaption" "figure"
        "footer" "form" "h1" "h2" "h3" "h4" "h5" "h6" "header" "hr" "li" "main" "nav" "ol" "p" "pre" "section"
        "table" "tr" "ul"))
    (define html-text-paragraph '("blockquote" "dl" "h1" "h2" "h3" "h4" "h5" "h6" "ol" "p" "pre" "table" "ul"))
    ;; what may stand in <head>; anything else, or visible text, ends it (HTML5's "in head" mode)
    (define html-head-content '("base" "basefont" "bgsound" "link" "meta" "noscript" "script" "style" "template" "title"))
    ;; elements whose content is not markup: it runs to the matching end tag
    (define html-raw-text '("script" "style" "textarea" "title" "xmp"))

    (define (html-text-option opts key default)
      (let loop ((o opts))
        (cond ((or (null? o) (null? (cdr o))) default)
              ((eq? (car o) key) (cadr o))
              (else (loop (cddr o))))))

    (define (html-space? c)
      (or (char=? c #\space) (char=? c #\tab) (char=? c #\newline) (char=? c #\return)
          (char=? c (integer->char 12)) (char=? c (integer->char #xa0))))

    (define html-space-run (regexp "[ \\t\\n\\r\\f\\x{a0}]+"))

    ;; A tag's name: the characters up to a space, "/" or ">".
    (define html-tag-name-rx (regexp "[^ \\t\\n\\r\\f\\x{a0}/>]*"))

    ;; The rest of a tag after its name, up to and with its ">": a quote right after "=" (spaces between) opens a
    ;; value that runs to the same quote and may hold ">"; any other quote is an ordinary character. \G anchors it
    ;; where the search starts, and the possessive repeats keep a value without its closing quote from matching
    ;; another way, so such a tag does not end.
    (define html-tag-rest-rx
      (regexp "\\G(?:=[ \\t\\n\\r\\f\\x{a0}]*+(?:\"[^\"]*+\"|'[^']*+'|(?![\"']))|[^>=])*+>"))

    ;; the index of the first needle in s at or after i, #f if none (html-find-ci: ASCII case ignored). Both search
    ;; from the string's cached position, not from its start.
    (define (html-find s needle i) (and (<= i (string-length s)) (string-index-of s needle i)))
    (define (html-find-ci s needle i)
      (let ((found (and (<= i (string-length s))
                        (regexp-match-positions (regexp (string-append "(?i)" (regexp-quote needle))) s i))))
        (and found (caar found))))

    ;; the index past the name of a tag whose name starts at i
    (define (html-name-end s i) (cdar (regexp-match-positions html-tag-name-rx s i)))

    ;; after the name of a tag that starts at i: the index past its ">" (quoted attribute values may hold ">"),
    ;; #f when the tag does not end
    (define (html-tag-end s i)
      (let ((found (and (<= i (string-length s)) (regexp-match-positions html-tag-rest-rx s i))))
        (and found (cdar found))))

    (define (html->text html . opts)
      (let* ((skip-tags (html-text-option opts 'skip html-text-skip))
             (block-tags (html-text-option opts 'block html-text-block))
             (n (string-length html))
             (lines '())                 ; finished lines, last first
             (line (open-output-string))
             (col 0)
             (space? #f)                 ; a space is due before the next word
             (pending 0)                 ; 1: start a new line, 2: and leave a blank line
             (skipping '())              ; the open skipped elements, innermost first
             (pre 0))
        (define (finish-line!)
          (set! lines (cons (get-output-string line) lines))
          (set! line (open-output-string))
          (set! col 0)
          (set! space? #f))
        (define (apply-pending!)
          (when (> pending 0)
            (when (> col 0) (finish-line!))
            (when (and (= pending 2) (pair? lines) (not (string=? (car lines) "")))
              (set! lines (cons "" lines)))
            (set! pending 0)))
        (define (break! kind) (set! pending (max pending kind)) (set! space? #f))
        (define (char! c)
          (write-char c line)
          (set! col (+ col 1)))
        (define (leave-head!)
          (set! skipping (let drop ((s skipping))
                           (cond ((null? s) '())
                                 ((string=? (car s) "head") (drop (cdr s)))
                                 (else (cons (car s) (drop (cdr s))))))))
        (define (text! s)
          (when (and (equal? skipping '("head")) (not (string=? (regexp-replace-all html-space-run "" s) "")))
            (leave-head!))
          (when (and (null? skipping) (not (string=? s "")))
            (if (> pre 0)
                (let ((lines (string-split (string-replace s "\r" "") "\n")))
                  (apply-pending!)
                  (write-string (car lines) line)
                  (set! col (+ col (string-length (car lines))))
                  (for-each (lambda (l) (finish-line!) (write-string l line) (set! col (string-length l)))
                            (cdr lines)))
                ;; one space for each run of whitespace; a space at either end joins this text to its neighbours
                (let* ((run (regexp-replace-all html-space-run " " s))
                       (lead? (string-prefix? run " "))
                       (trail? (and (> (string-length run) 1) (string-suffix? run " ")))
                       (core (substring run (if lead? 1 0) (- (string-length run) (if trail? 1 0)))))
                  (cond ((string=? core "") (when (> col 0) (set! space? #t)))
                        (else
                         (apply-pending!)
                         (when (and (or space? lead?) (> col 0)) (write-char #\space line) (set! col (+ col 1)))
                         (write-string core line)
                         (set! col (+ col (string-length core)))
                         (set! space? trail?)))))))
        (define (start-tag! name)
          (when (and (member "head" skipping) (not (member name html-head-content)))
            (leave-head!))
          (cond ((and (member name skip-tags) (not (member name void-elements)))
                 (set! skipping (cons name skipping))))
          (when (null? skipping)
            (cond ((string=? name "br")
                   (apply-pending!)
                   (if (and (= col 0) (null? lines)) #f (finish-line!)))
                  ((member name block-tags) (break! (if (member name html-text-paragraph) 2 1))))
            (when (string=? name "pre") (set! pre (+ pre 1)))))
        (define (end-tag! name)
          (if (member name skipping)
              (set! skipping (let drop ((s skipping)) (if (string=? (car s) name) (cdr s) (drop (cdr s)))))
              (when (null? skipping)
                (when (and (string=? name "pre") (> pre 0)) (set! pre (- pre 1)))
                (cond ((member name '("td" "th")) (when (> col 0) (set! space? #t)))
                      ((and (member name block-tags) (not (string=? name "br")))
                       (break! (if (member name html-text-paragraph) 2 1)))))))
        (let loop ((i 0))
          (when (< i n)
            (let ((lt (html-find html "<" i)))
              (if (not lt)
                  (text! (html-unescape (substring html i n)))
                  (begin
                    (when (> lt i) (text! (html-unescape (substring html i lt))))
                    (let ((next (and (< (+ lt 1) n) (string-ref html (+ lt 1)))))
                      (cond
                        ((not next) (text! "<") (loop n))
                        ((and (<= (+ lt 4) n) (string=? (substring html lt (+ lt 4)) "<!--"))
                         (let ((close (html-find html "-->" (+ lt 4))))
                           (loop (if close (+ close 3) n))))
                        ((or (char=? next #\!) (char=? next #\?))
                         (let ((close (html-find html ">" lt)))
                           (loop (if close (+ close 1) n))))
                        ((or (char-alphabetic? next)
                             (and (char=? next #\/) (< (+ lt 2) n) (char-alphabetic? (string-ref html (+ lt 2)))))
                         (let* ((end? (char=? next #\/))
                                (name-start (+ lt (if end? 2 1)))
                                (name-end (html-name-end html name-start))
                                (name (string-downcase (substring html name-start name-end)))
                                (after (html-tag-end html name-end)))
                           (cond
                             ((not after) (loop n))
                             (end? (end-tag! name) (loop after))
                             ((member name html-raw-text)
                              (let* ((close (html-find-ci html (string-append "</" name) after))
                                     (content (substring html after (or close n))))
                                (start-tag! name)
                                (text! (if (member name '("textarea" "title")) (html-unescape content) content))
                                (end-tag! name)
                                (loop (if close (or (html-tag-end html (+ close 2 (string-length name))) n) n))))
                             (else (start-tag! name) (loop after)))))
                        (else (text! "<") (loop (+ lt 1))))))))))
        (when (> col 0) (finish-line!))
        ;; the lines in order, without trailing spaces, blank runs folded to one, none at either end
        (let fold ((ls lines) (out '()))
          (if (null? ls)
              (let trim-end ((out (reverse out)))
                (if (and (pair? out) (string=? (car out) "")) (trim-end (cdr out))
                    (string-join (let trim-start ((o (reverse out)))
                                   (if (and (pair? o) (string=? (car o) "")) (trim-start (cdr o)) o))
                                 "\n")))
              (let ((l (html-rtrim (car ls))))
                (fold (cdr ls) (if (and (string=? l "") (pair? out) (string=? (car out) "")) out (cons l out))))))))

    (define (html-rtrim s)
      (let loop ((k (string-length s)))
        (if (and (> k 0) (html-space? (string-ref s (- k 1)))) (loop (- k 1)) (substring s 0 k))))

    ;; ---- plain text as a mail body ----------------------------------------------

    (define text-url-rx (regexp "https?://[^\\s<>\"]+"))
    (define text-paragraph-rx (regexp "\\n\\s*\\n"))

    (define (text-escape s)
      (string-replace (string-replace (string-replace s "&" "&amp;") "<" "&lt;") ">" "&gt;"))

    (define (text-strip-url-tail url)
      (let loop ((k (string-length url)))
        (if (and (> k 0) (memv (string-ref url (- k 1)) '(#\. #\, #\; #\: #\))))
            (loop (- k 1))
            (substring url 0 k))))

    (define (text-link-urls s)
      (let ((out (open-output-string)))
        (let loop ((start 0))
          (let ((m (regexp-match-positions text-url-rx s start)))
            (if (not m)
                (begin (write-string (substring s start (string-length s)) out) (get-output-string out))
                (let* ((whole (substring s (caar m) (cdar m)))
                       (url (text-strip-url-tail whole)))
                  (write-string (substring s start (caar m)) out)
                  (write-string (string-append "<a href=\"" url "\">" url "</a>") out)
                  (write-string (substring whole (string-length url) (string-length whole)) out)
                  (loop (cdar m))))))))

    (define (text->html text)
      (string-append
       "<div>"
       (string-join (map (lambda (para)
                           (string-append "<p>" (string-replace (text-link-urls (text-escape (string-trim para))) "\n" "<br>\n")
                                          "</p>"))
                         (let ((parts (regexp-split text-paragraph-rx (string-trim text))))
                           (if (null? parts) '("") parts)))
                    "\n")
       "</div>"))

    ;; ---- table style --------------------------------------------------------

    (define (html-row cell-tag cells)
      (cons 'tr (map (lambda (c) (list (string->symbol cell-tag) c)) cells)))

    ;; A (creme table) style function producing a real <table>, with
    ;; <thead>/<tbody>/<tfoot> wrapping whichever sections are present and
    ;; <th> cells for header rows (vs. <td> for body/footer rows). Ignores
    ;; `widths`/`aligns`: a browser lays out column widths and text alignment
    ;; itself.
    (define (html-style request cells widths aligns)
      (case request
        ((top) "<table>")
        ((bottom) "</table>")
        ((header-open) "<thead>")
        ((header-close) "</thead>")
        ((body-open) "<tbody>")
        ((body-close) "</tbody>")
        ((footer-open) "<tfoot>")
        ((footer-close) "</tfoot>")
        ((header-row) (html->string (html-row "th" cells)))
        ((row footer-row) (html->string (html-row "td" cells)))
        (else (error "table style: unknown request" request))))))
