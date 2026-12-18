;; (creme string): thin re-export frontend over (creme builtin string), plus
;; four procedures written here in plain R7RS:
;;
;;   (string-wrap text width)          -> the lines of text filled to at most
;;       width characters: words are the runs between whitespace, joined by
;;       one space; a word longer than width is cut into width-sized pieces.
;;       "" (or only whitespace) gives ().
;;   (string-similarity a b)           -> 0.0 .. 1.0, 2*M/T where M counts the
;;       characters of the longest common blocks found recursively
;;       (Ratcliff/Obershelp, as Python's difflib.SequenceMatcher(None, a,
;;       b).ratio() without its junk heuristics); 1.0 for two empty strings.
;;   (string-normalize-spaces text)   -> the words of text (the runs between
;;       whitespace) joined by single spaces: XPath's normalize-space,
;;       Python's " ".join(text.split()).
;;   (string-blank? s) -> whether s is empty or only whitespace
;;   (presence x) -> x when it is a non-empty string, else #f
;;   (string-or-empty x) -> x when it is a string, else "" (for text that may be missing)
;;   (text-of x [otherwise]) -> x when it is a string, a number as text; anything
;;       else otherwise (default ""), which may be a procedure to call with x
;;   (normalize-newlines s) -> s with CRLF and lone CR as LF
;;   (string-words s) -> the whitespace-separated words of s ('() for blank)
;;   (string-split-trim s sep) -> the pieces of s at sep, trimmed, without empty ones
;;   (parse-number s) -> the number s says (trimmed), as an inexact real, or #f
;;   (string-split-once s sep) -> (before after) at the first sep, (s) without one
;;   (closest-matches word choices [n [cutoff]]) -> up to n (default 3) of the
;;       strings in choices whose similarity to word is at least cutoff
;;       (default 0.6), most similar first; equal scores keep the order of
;;       choices. For "did you mean" and fuzzy name lookup.
(define-library (creme string)
  (import (scheme base) (only (scheme char) char-whitespace?) (only (scheme cxr) caddr) (creme builtin string))
  (export string-contains? string-downcase string-index-of string-join
          string-pad string-pad-right string-prefix? string-repeat
          string-replace string-reverse string-split string-suffix?
          string-translate string-trim string-trim-left string-trim-right string-upcase
          string-take string-take-right string-lines
          string-wrap string-similarity closest-matches string-normalize-spaces
          string-blank? presence string-or-empty string-split-once
          text-of normalize-newlines string-words string-split-trim parse-number)
  (begin
    ;; (string-blank? s) -> whether s is empty or only whitespace
    (define (string-blank? s) (string=? (string-trim s) ""))

    ;; (presence x) -> x when it is a non-empty string, else #f
    (define (presence x) (and (string? x) (not (string=? x "")) x))

    ;; (string-or-empty x) -> x when it is a string, else ""
    (define (string-or-empty x) (if (string? x) x ""))

    ;; (text-of x [otherwise])
    (define (text-of x . otherwise)
      (cond ((string? x) x)
            ((number? x) (number->string x))
            ((null? otherwise) "")
            ((procedure? (car otherwise)) ((car otherwise) x))
            (else (car otherwise))))

    ;; (normalize-newlines s)
    (define (normalize-newlines s)
      (if (string-contains? s "\r")
          (string-replace (string-replace s "\r\n" "\n") "\r" "\n")
          s))

    ;; (string-words s)
    (define (string-words s) (words-of s))

    ;; (string-split-trim s sep)
    (define (string-split-trim s sep)
      (let loop ((ps (string-split s sep)) (out '()))
        (cond ((null? ps) (reverse out))
              ((string=? (string-trim (car ps)) "") (loop (cdr ps) out))
              (else (loop (cdr ps) (cons (string-trim (car ps)) out))))))

    ;; (parse-number s)
    (define (parse-number s)
      (let ((n (string->number (string-trim s))))
        (and n (real? n) (inexact n))))

    ;; (string-split-once s sep) -> (before after) at the first sep, or (s) when there is none
    (define (string-split-once s sep)
      (let ((i (string-index-of s sep)))
        (if (and i (>= i 0))
            (list (substring s 0 i) (substring s (+ i (string-length sep)) (string-length s)))
            (list s))))

    (define (words-of text)
      (let loop ((i 0) (start #f) (out '()))
        (cond ((= i (string-length text))
               (reverse (if start (cons (substring text start i) out) out)))
              ((char-whitespace? (string-ref text i))
               (loop (+ i 1) #f (if start (cons (substring text start i) out) out)))
              (else (loop (+ i 1) (or start i) out)))))

    (define (pieces word width)
      (if (<= (string-length word) width)
          (list word)
          (cons (substring word 0 width) (pieces (substring word width (string-length word)) width))))

    (define (string-wrap text width)
      (unless (and (exact-integer? width) (> width 0))
        (error "string-wrap: width must be a positive integer" width))
      (let loop ((ws (apply append (map (lambda (w) (pieces w width)) (words-of text))))
                 (line #f)
                 (out '()))
        (cond ((null? ws) (reverse (if line (cons line out) out)))
              ((not line) (loop (cdr ws) (car ws) out))
              ((<= (+ (string-length line) 1 (string-length (car ws))) width)
               (loop (cdr ws) (string-append line " " (car ws)) out))
              (else (loop (cdr ws) (car ws) (cons line out))))))

    ;; The longest common block of a[alo,ahi) and b[blo,bhi) as (i j k): the first one found going through a, then
    ;; b, as difflib's find_longest_match. prev/cur hold, at j+1, the length of the block ending at (i, j).
    (define (longest-block a b alo ahi blo bhi)
      (let iloop ((i alo) (prev (make-vector (+ (string-length b) 1) 0)) (bi alo) (bj blo) (bk 0))
        (if (>= i ahi)
            (list bi bj bk)
            (let ((cur (make-vector (+ (string-length b) 1) 0)))
              (let jloop ((j blo) (bi bi) (bj bj) (bk bk))
                (cond ((>= j bhi) (iloop (+ i 1) cur bi bj bk))
                      ((char=? (string-ref a i) (string-ref b j))
                       (let ((k (+ 1 (if (> j blo) (vector-ref prev j) 0))))
                         (vector-set! cur (+ j 1) k)
                         (if (> k bk)
                             (jloop (+ j 1) (+ (- i k) 1) (+ (- j k) 1) k)
                             (jloop (+ j 1) bi bj bk))))
                      (else (jloop (+ j 1) bi bj bk))))))))

    (define (matched a b alo ahi blo bhi)
      (let* ((m (longest-block a b alo ahi blo bhi)) (i (car m)) (j (cadr m)) (k (caddr m)))
        (if (= k 0)
            0
            (+ k
               (if (and (< alo i) (< blo j)) (matched a b alo i blo j) 0)
               (if (and (< (+ i k) ahi) (< (+ j k) bhi)) (matched a b (+ i k) ahi (+ j k) bhi) 0)))))

    (define (string-similarity a b)
      (let ((total (+ (string-length a) (string-length b))))
        (if (= total 0)
            1.0
            (/ (* 2.0 (matched a b 0 (string-length a) 0 (string-length b))) total))))

    (define (closest-matches word choices . opts)
      (let* ((n (if (pair? opts) (car opts) 3))
             (cutoff (if (and (pair? opts) (pair? (cdr opts))) (cadr opts) 0.6))
             (scored (let loop ((cs choices) (out '()))
                       (if (null? cs)
                           (reverse out)
                           (let ((r (string-similarity (car cs) word)))
                             (loop (cdr cs) (if (>= r cutoff) (cons (cons r (car cs)) out) out)))))))
        ;; a stable insertion by score: a later choice goes after an earlier one with the same score
        (let loop ((xs scored) (sorted '()))
          (if (null? xs)
              (let take-n ((s sorted) (k n) (out '()))
                (if (or (null? s) (<= k 0)) (reverse out) (take-n (cdr s) (- k 1) (cons (cdar s) out))))
              (loop (cdr xs)
                    (let insert ((s sorted))
                      (cond ((null? s) (list (car xs)))
                            ((> (caar xs) (caar s)) (cons (car xs) s))
                            (else (cons (car s) (insert (cdr s)))))))))))))
