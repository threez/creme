;; (creme sql): a frontend over (creme builtin sql), plus sql-rows:
;;
;;   (sql-rows conn sql param ...)  the rows as plain data, a list of alists
;;                                  with symbol keys and NULL as #f, so that
;;                                  (creme data)'s ref reads them:
;;                                  (ref (car rows) 'job)
(define-library (creme sql)
  (import (scheme base) (creme builtin sql))
  (export csv-import! sql-close sql-connection? sql-execute sql-open
          sql-query sql-rows sql-scalar)
  (begin
    (define (sql-rows conn sql . params)
      (map (lambda (row)
             (map (lambda (column)
                    (cons (string->symbol (car column)) (if (null? (cdr column)) #f (cdr column))))
                  row))
           (vector->list (apply sql-query conn sql params))))))
