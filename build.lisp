;;;; Build with: sbcl --non-interactive --load build.lisp
(require :asdf)
(let* ((*default-pathname-defaults*
         (uiop:pathname-directory-pathname *load-truename*))
       (system (merge-pathnames "security-tools.asd" *default-pathname-defaults*)))
  (asdf:load-asd system)
  (asdf:load-system "security-tools" :force t)
  (ensure-directories-exist (merge-pathnames "bin/security-tools"))
  (format t "Building bin/security-tools...~%")
  (sb-ext:save-lisp-and-die "bin/security-tools"
                            :toplevel (uiop:find-symbol* :main :security-tools)
                            :executable t
                            :save-runtime-options t))
