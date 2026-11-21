#!/usr/bin/sbcl --script
;;;; Run with: sbcl --script test/run-tests.lisp
(require :asdf)
(let* ((directory (uiop:pathname-directory-pathname *load-truename*))
       (*default-pathname-defaults* (uiop:pathname-parent-directory-pathname directory)))
  (asdf:load-asd (merge-pathnames "security-tools.asd"))
  (handler-case
      (progn (asdf:load-system "security-tools/test")
             (uiop:quit (if (uiop:symbol-call :security-tools/test :run-tests) 0 1)))
    (error (condition)
      (format *error-output* "Unable to load tests: ~a~%" condition)
      (uiop:quit 1))))
