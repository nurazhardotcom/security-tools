#!/usr/bin/sbcl --script
;;;; Run with: sbcl --script run.lisp <tool> <arguments>
(require :asdf)
(let* ((*default-pathname-defaults*
         (uiop:pathname-directory-pathname *load-truename*))
       (system (merge-pathnames "security-tools.asd" *default-pathname-defaults*)))
  (asdf:load-asd system)
  (handler-case
      (progn
        (asdf:load-system "security-tools")
        (uiop:symbol-call :security-tools :main))
    (error (condition)
      (format *error-output* "Unable to load security-tools: ~a~%" condition)
      (uiop:quit 1))))
