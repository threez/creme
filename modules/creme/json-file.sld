;; ===========================================================================
;; (creme json-file): a program's state kept in a JSON file, as plain data
;; (see (creme data)).
;;
;;   (json-file-read path)          -> the file's data, or #f when the file
;;   (json-file-read path default)     is missing or is not JSON (or default)
;;   (json-file-write! path data)   -> writes data as indented JSON. The file
;;                                     is written next to path and renamed
;;                                     over it, so a reader never sees half
;;                                     of it; missing directories are made.
;; ===========================================================================

(define-library (creme json-file)
  (import (scheme base) (creme data) (creme file) (creme path))
  (export json-file-read json-file-write!)
  (begin
    (define (json-file-read path . default)
      (let ((otherwise (if (null? default) #f (car default))))
        (if (file-exists? path)
            (guard (e (#t otherwise))
              (json->data (file-read path)))
            otherwise)))

    (define (json-file-write! path data)
      (let ((tmp (string-append path ".tmp")))
        (create-directory (dirname path))
        (file-write tmp (string-append (data->json data 'pretty) "\n"))
        (rename-file tmp path)))))
