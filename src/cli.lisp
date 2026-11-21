;;;; src/cli.lisp
(in-package :security-tools)

(defun usage (&optional (stream *standard-output*))
  (format stream "Usage: security-tools <tool> <arguments>~%~%~
Tools:~%~
  prioritize <in.csv> [out.csv]       Vulnerability remediation prioritizer~%~
  triage <in.csv> [out.csv]           Security findings triage~%~
  classify <in.csv> [out.csv]         Privileged-access request classifier~%~
  tickets <in.csv> [out.csv]          Policy-to-ticket generator~%~
  match <roles.csv> <jobs.csv> [out.csv]~%~
                                     IAM/PAM job-matching assistant~%~
  summarize <in.csv> [flags.csv]      Access review summarizer~%~
  help                               Show this help~%"))

(defun write-csv-result (rows output)
  (let ((csv (security.core:maps->csv rows)))
    (if output
        (security.core:write-text-file output csv)
        (write-line csv))
    0))

(defun run-csv-tool (function arguments)
  (unless (<= 1 (length arguments) 2)
    (return-from run-csv-tool nil))
  (write-csv-result
   (funcall function (or (security.core:read-csv-file (first arguments)) nil))
   (second arguments)))

(defun run-summary (arguments)
  (unless (<= 1 (length arguments) 2) (return-from run-summary nil))
  (let* ((summary (security.summarizer:summarize
                   (or (security.core:read-csv-file (first arguments)) nil)))
         (output (second arguments)))
    (write-line (security.summarizer:summary->edn summary))
    (when output
      (security.core:write-text-file
       output
       (security.core:maps->csv
        (append (security.core:row-get summary :duplicate_grants)
                (security.core:row-get summary :orphaned_access)
                (security.core:row-get summary :unused_access_over_90d)
                (security.core:row-get summary :usage_unknown)))))
    0))

(defun dispatch (arguments)
  (if (null arguments)
      (progn (usage *error-output*) 1)
      (let ((tool (first arguments)) (args (rest arguments)))
        (cond
          ((member tool '("help" "--help" "-h") :test #'string=) (usage) 0)
          ((string= tool "prioritize")
           (run-csv-tool #'security.prioritizer:prioritize args))
          ((string= tool "triage") (run-csv-tool #'security.triage:triage args))
          ((string= tool "classify")
           (run-csv-tool #'security.classifier:classify args))
          ((string= tool "tickets")
           (run-csv-tool #'security.tickets:generate-tickets args))
          ((string= tool "match")
           (let ((roles (first args)) (jobs (second args)) (output (third args)))
             (unless (and roles jobs (null (fourth args)))
               (return-from dispatch (progn (usage *error-output*) 1)))
             (write-csv-result
              (security.matcher:match-all
               (or (security.core:read-csv-file roles) nil)
               (or (security.core:read-csv-file jobs) nil)) output)))
          ((string= tool "summarize") (run-summary args))
          (t (format *error-output* "Unknown tool: ~a~%" tool)
             (usage *error-output*) 1)))))

(defun run-command (arguments)
  (let ((result (dispatch arguments)))
    (if result result (progn (usage *error-output*) 1))))

(defun main ()
  "SBCL command-line and saved-executable entry point."
  (uiop:quit
   (handler-case (run-command (uiop:command-line-arguments))
     (error (condition)
       (format *error-output* "security-tools: ~a~%" condition)
       1))))
