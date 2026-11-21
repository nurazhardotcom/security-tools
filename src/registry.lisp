;;;; src/registry.lisp
;;;;
;;;; The toolkit's shape lives here and nowhere else: the CLI dispatch, help
;;;; output, `commands` report, CI exercise loop, and the documentation checks
;;;; in test/coherence-test.lisp all read this table.  Adding an analyzer means
;;;; adding one entry, one file, one ASDF component, and one sample CSV; the
;;;; coherence tests fail until every one of those agrees.
(in-package :security.registry)

;;; The help command delegates to the CLI's renderer, which is defined in
;;; src/cli.lisp; declaring it here keeps the cross-file boundary explicit.
(declaim (ftype (function (&optional t) t) security-tools:print-usage))

(defparameter +version+ "2.2.0"
  "Toolkit version.  security-tools.asd and CHANGELOG.md must agree.")

(defparameter +project+ "security-tools"
  "Executable and product name used by help and version output.")

(defstruct (command
            (:constructor %make-command
                (name category kind summary usage inputs arity max-arity output
                      function &optional aliases)))
  (name "" :type string :read-only t)
  (category :generic :type keyword :read-only t)
  (kind :rows :type keyword :read-only t)
  (summary "" :type string :read-only t)
  (usage "" :type string :read-only t)
  (inputs nil :type list :read-only t)
  (arity 0 :type (integer 0 2) :read-only t)
  (max-arity 0 :type (integer 0 3) :read-only t)
  (output :csv :type keyword :read-only t)
  (function nil :read-only t)
  (aliases nil :type list :read-only t))

(defun samples-root ()
  "The data/ directory that holds the declared sample inputs."
  (merge-pathnames "data/" (uiop:getcwd)))

(defun run-demo (arguments)
  "Run every analyzer against its declared sample data, writing into one
output directory.  Reports one line per analyzer and returns an exit status."
  (let* ((directory (uiop:ensure-directory-pathname (first arguments)))
         (samples (samples-root))
         (ran 0) (failures 0))
    (ensure-directories-exist directory)
    (dolist (command (analyzers))
      (handler-case
          (let ((inputs (mapcar #'security.core:read-csv-file
                                (command-input-paths command samples)))
                (output (command-output-path command directory)))
            (ecase (command-kind command)
              ((:rows :match)
               (security.core:write-text-file
                output (security.core:maps->csv (apply (command-function command) inputs))))
              (:summary
               (let ((summary (apply (command-function command) inputs)))
                 (security.core:write-text-file
                  output (security.summarizer:summary->edn summary))
                 (security.core:write-text-file
                  (command-flags-path command directory)
                  (security.core:maps->csv
                   (security.summarizer:summary-flags summary))))))
            (incf ran)
            (format t "ok ~a -> ~a~%" (command-name command) (namestring output)))
        (error (condition)
          (incf failures)
          (format *error-output* "failed ~a: ~a~%" (command-name command) condition))))
    (format t "~d analyzers exercised, ~d failed~%" ran failures)
    (if (zerop failures) 0 1)))

(defparameter *commands*
  (list
   ;; IAM and PAM analyzers: identity, federation, credential, secret, mesh, privilege.
   (%make-command "identities" :iam-pam :rows
                  "Identity lifecycle, ownership, dormancy, and MFA audit"
                  "identities <in.csv> [out.csv]" '("identities.csv")
                  1 2 :csv 'security.identity:audit-identities)
   (%make-command "federation" :iam-pam :rows
                  "SSO/OIDC/SAML trust, signing, domain, and MFA boundary audit"
                  "federation <in.csv> [out.csv]" '("federation.csv")
                  1 2 :csv 'security.federation:audit-federation)
   (%make-command "proofs" :iam-pam :rows
                  "Privacy-credential issuer, holder, audience, and replay audit"
                  "proofs <in.csv> [out.csv]" '("credentials.csv")
                  1 2 :csv 'security.proofs:audit-proofs)
   (%make-command "secrets" :iam-pam :rows
                  "Secret ownership, rotation, use, and lease-bound audit"
                  "secrets <in.csv> [out.csv]" '("secrets.csv")
                  1 2 :csv 'security.secrets:audit-secrets)
   (%make-command "tailnet" :iam-pam :rows
                  "Mesh identity and source/destination/port ACL boundary audit"
                  "tailnet <in.csv> [out.csv]" '("tailnet.csv")
                  1 2 :csv 'security.tailnet:audit-tailnet)
   (%make-command "pam" :iam-pam :rows
                  "Just-in-time privilege, approval, expiry, and session audit"
                  "pam <in.csv> [out.csv]" '("pam.csv")
                  1 2 :csv 'security.pam:audit-pam)
   ;; Generic security analyzers: priority, triage, classification, tickets, matching, review.
   (%make-command "prioritize" :generic :rows
                  "Weighted vulnerability remediation prioritization"
                  "prioritize <in.csv> [out.csv]" '("vulns.csv")
                  1 2 :csv 'security.prioritizer:prioritize)
   (%make-command "triage" :generic :rows
                  "Ordered security finding triage"
                  "triage <in.csv> [out.csv]" '("findings.csv")
                  1 2 :csv 'security.triage:triage)
   (%make-command "classify" :generic :rows
                  "Privileged-access request classification"
                  "classify <in.csv> [out.csv]" '("requests.csv")
                  1 2 :csv 'security.classifier:classify)
   (%make-command "tickets" :generic :rows
                  "Policy-to-ticket generation with acceptance criteria"
                  "tickets <in.csv> [out.csv]" '("policies.csv")
                  1 2 :csv 'security.tickets:generate-tickets)
   (%make-command "match" :generic :match
                  "IAM/PAM role matching with ranked alternatives"
                  "match <roles.csv> <jobs.csv> [out.csv]" '("roles.csv" "jobs.csv")
                  2 3 :csv 'security.matcher:match-all)
   (%make-command "summarize" :generic :summary
                  "Access review rollups, duplicates, and unused access flags"
                  "summarize <in.csv> [flags.csv]" '("access_reviews.csv")
                  1 2 :edn 'security.summarizer:summarize)
   ;; Meta commands: the toolkit describing and exercising itself.
   (%make-command "help" :meta :meta
                  "Show this help" "help" nil 0 1 :text
                  (lambda (arguments)
                    (declare (ignore arguments))
                    (security-tools:print-usage) 0)
                  '("--help" "-h"))
   (%make-command "version" :meta :meta
                  "Show the toolkit version and runtime" "version" nil 0 1 :text
                  (lambda (arguments)
                    (declare (ignore arguments))
                    (format t "~a ~a on SBCL ~a~%" +project+ +version+
                            (lisp-implementation-version))
                    0)
                  '("--version" "-V"))
   (%make-command "commands" :meta :meta
                  "Print the command registry as CSV" "commands" nil 0 1 :csv
                  (lambda (arguments)
                    (declare (ignore arguments))
                    (write-line (commands->csv))
                    0))
   (%make-command "demo" :meta :meta
                  "Run every analyzer against its bundled sample data"
                  "demo <output-dir>" nil 1 1 :text
                  #'run-demo)))

(defun categories ()
  "The category order used by help output and the registry report."
  '((:iam-pam . "IAM/PAM analyzers")
    (:generic . "Generic security analyzers")
    (:meta . "Meta commands")))

(defun category-label (category)
  (or (cdr (assoc category (categories) :test #'eq)) "uncategorised"))

(defun commands ()
  "Every registered command, in registry order."
  *commands*)

(defun analyzers ()
  (remove :meta (commands) :key #'command-category :test #'eq))

(defun command-alias-p (command name)
  (and (member name (command-aliases command) :test #'string=) t))

(defun command-by-name (name)
  "Find NAME, or an alias of it, as a command; NIL when unregistered."
  (and (stringp name) (string/= name "")
       (or (find name (commands) :key #'command-name :test #'string=)
           (find-if (lambda (command) (command-alias-p command name)) (commands)))))

(defun command-names ()
  (mapcar #'command-name (commands)))

(defun command-input-paths (command &optional (root *default-pathname-defaults*))
  "Resolve COMMAND's declared sample inputs, such as pam.csv, against ROOT."
  (mapcar (lambda (file) (merge-pathnames file root))
          (command-inputs command)))

(defun command-output-path (command directory)
  "Path a demo run writes for COMMAND, or NIL for meta commands."
  (case (command-kind command)
    (:rows (merge-pathnames (format nil "~a.csv" (command-name command)) directory))
    (:match (merge-pathnames (format nil "~a.csv" (command-name command)) directory))
    (:summary (merge-pathnames (format nil "~a.edn" (command-name command)) directory))
    (t nil)))

(defun command-flags-path (command directory)
  (and (eq (command-kind command) :summary)
       (merge-pathnames (format nil "~a-flags.csv" (command-name command)) directory)))

(defun command-arity-ok-p (command arguments)
  (<= (command-arity command) (length arguments) (command-max-arity command)))

(defun commands->rows ()
  "The registry as ordered rows: name, category, kind, arity, usage, inputs, output, summary."
  (mapcar (lambda (command)
            (security.core:row-assoc
             nil
             :name (command-name command)
             :category (string-downcase (symbol-name (command-category command)))
             :kind (string-downcase (symbol-name (command-kind command)))
             :arity (format nil "~d-~d" (command-arity command) (command-max-arity command))
             :usage (command-usage command)
             :inputs (security.core:string-join ";" (command-inputs command))
             :output (string-downcase (symbol-name (command-output command)))
             :summary (command-summary command)))
          (commands)))

(defun commands->csv ()
  (security.core:maps->csv (commands->rows)))

