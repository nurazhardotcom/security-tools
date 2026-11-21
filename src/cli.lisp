;;;; src/cli.lisp
;;;;
;;;; The CLI is a thin adapter: the command table (src/registry.lisp) decides
;;;; what exists, what it is called, how many arguments it takes, and where its
;;;; sample data lives.  File I/O, exit codes, and error reporting live here.
(in-package :security-tools)

(defun command-usage-line (command)
  (let ((aliases (security.registry:command-aliases command)))
    (if aliases
        (format nil "~a (aliases: ~{~a~^, ~})"
                (security.registry:command-usage command) aliases)
        (security.registry:command-usage command))))

(defun print-usage (&optional (stream *standard-output*))
  "Render help from the registry, so help text can never drift from dispatch."
  (format stream "~a ~a - deterministic IAM, PAM, and security analyzers for SBCL~2%~
Usage: security-tools <command> <arguments>~%"
          security.registry:+project+ security.registry:+version+)
  (dolist (group (security.registry:categories))
    (let ((members (remove-if-not
                    (lambda (command)
                      (eq (car group) (security.registry:command-category command)))
                    (security.registry:commands))))
      (when members
        (format stream "~%~a:~%" (cdr group))
        (dolist (command members)
          (format stream "  ~34a  ~a~%"
                  (command-usage-line command)
                  (security.registry:command-summary command))))))
  (format stream "~%Every analyzer writes CSV to standard output unless an output path is given.~%~
Run 'security-tools commands' for the registry as CSV, or~%~
'security-tools demo <output-dir>' to exercise every analyzer against data/.~%"))

(defun write-csv-result (rows output)
  (let ((csv (security.core:maps->csv rows)))
    (if output
        (security.core:write-text-file output csv)
        (write-line csv))
    0))

(defun wrong-arguments (command)
  (format *error-output* "~a: wrong number of arguments~%Usage: security-tools ~a~%"
          (security.registry:command-name command)
          (security.registry:command-usage command))
  1)

(defmacro with-arity (command arguments &body body)
  "Run BODY when ARGUMENTS satisfies COMMAND's declared arity, else explain."
  `(if (security.registry:command-arity-ok-p ,command ,arguments)
       (progn ,@body)
       (wrong-arguments ,command)))

(defun run-rows (command arguments)
  (with-arity command arguments
    (write-csv-result
     (funcall (security.registry:command-function command)
              (security.core:read-csv-file (first arguments)))
     (second arguments))))

(defun run-match (command arguments)
  (with-arity command arguments
    (write-csv-result
     (funcall (security.registry:command-function command)
              (security.core:read-csv-file (first arguments))
              (security.core:read-csv-file (second arguments)))
     (third arguments))))

(defun run-summary (command arguments)
  (with-arity command arguments
    (let ((summary (funcall (security.registry:command-function command)
                            (security.core:read-csv-file (first arguments))))
          (output (second arguments)))
      (write-line (security.summarizer:summary->edn summary))
      (when output
        (security.core:write-text-file
         output
         (security.core:maps->csv (security.summarizer:summary-flags summary))))
      0)))

(defun run-command-object (command arguments)
  (ecase (security.registry:command-kind command)
    (:rows (run-rows command arguments))
    (:match (run-match command arguments))
    (:summary (run-summary command arguments))
    (:meta (with-arity command arguments
             (funcall (security.registry:command-function command) arguments)))))

(defun dispatch (arguments)
  "Run the command named by the first of ARGUMENTS; return an exit status."
  (if (null arguments)
      (progn (print-usage *error-output*) 1)
      (let ((command (security.registry:command-by-name (first arguments))))
        (if command
            (run-command-object command (rest arguments))
            (progn
              (format *error-output* "Unknown command: ~a~%" (first arguments))
              (print-usage *error-output*)
              1)))))

(defun run-command (arguments)
  "Entry point used by tests: DISPATCH, with a usage reminder on a nil status."
  (let ((result (dispatch arguments)))
    (or result (progn (print-usage *error-output*) 1))))

(defun main ()
  "SBCL command-line and saved-executable entry point."
  (uiop:quit
   (handler-case (run-command (uiop:command-line-arguments))
     (error (condition)
       (format *error-output* "security-tools: ~a~%" condition)
       1))))
