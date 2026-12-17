;; ===========================================================================
;; (creme json-file): a program's state kept in a JSON file, as plain data
;; (see (creme data)).
;;
;;   (json-file-read path)          -> the file's data, or #f when the file
;;   (json-file-read path default)     is missing or is not JSON (or default)
;;   (json-file-read path [default] 'exact)
;;                                  -> read as (json->data text 'exact):
;;                                     null, {} and [] stay distinct
;;   (json-file-write! path data)   -> writes data as indented JSON. The file
;;                                     is written next to path and renamed
;;                                     over it, so a reader never sees half
;;                                     of it; missing directories are made.
;;   (json-file-write! path data 'compact)
;;                                  -> the same, as one line
;; ===========================================================================

(define-library (creme json-file)
  (import (scheme base) (creme data) (creme file) (creme path))
  (export json-file-read json-file-write!)
  (begin
    ;; The symbol exact among the arguments asks for exact reading; the
    ;; other one, if any, is the default.
    (define (json-file-read path . rest)
      (let* ((exact? (memq 'exact rest))
             (others (let drop ((xs rest)) (cond ((null? xs) '()) ((eq? (car xs) 'exact) (drop (cdr xs)))
                                                 (else (cons (car xs) (drop (cdr xs)))))))
             (otherwise (if (null? others) #f (car others))))
        (if (file-exists? path)
            (guard (e (#t otherwise))
              (if exact? (json->data (file-read path) 'exact) (json->data (file-read path))))
            otherwise)))

    (define (json-file-write! path data . mode)
      (let ((tmp (string-append path ".tmp")))
        (let ((dir (dirname path))) (unless (string=? dir "") (create-directory dir)))
        (file-write tmp (string-append (if (memq 'compact mode) (data->json data) (data->json data 'pretty)) "\n"))
        (rename-file tmp path)))))
