;; (creme env): thin re-export frontend over (creme builtin env), plus
;;   (env-ref name)           the variable's value, or #f when it is not set
;;                            or is empty
;;   (env-ref name default)   default in that case
(define-library (creme env)
  (import (scheme base) (creme builtin env))
  (export delete-environment-variable! environment-variable-set?
          get-environment-variable get-environment-variables
          set-environment-variable! env-ref)
  (begin
    (define (env-ref name . default)
      (let ((v (get-environment-variable name)))
        (cond ((and v (not (string=? v ""))) v)
              ((pair? default) (car default))
              (else #f))))))
