;;;; test/coherence-test.lisp
;;;;
;;;; These tests are the monorepo's contract with itself.  The command registry
;;;; (src/registry.lisp) is the single source of truth: the CLI, README, CI
;;;; workflow, ASDF component list, and sample data must agree with it.  They
;;;; also keep the tree free of other runtimes' scaffolding.
(in-package :security-tools/test)

;;; Helpers -------------------------------------------------------------------
(defun project-file (name)
  (merge-pathnames name *project-root*))

(defun file-text (name)
  (uiop:read-file-string (project-file name) :external-format :utf-8))

(defun source-files (directory)
  "Base names of the Lisp files in DIRECTORY, sorted."
  (sort (mapcar #'pathname-name
                (directory (merge-pathnames (concatenate 'string directory "/*.lisp")
                                            *project-root*)))
        #'string<))

(defun data-files ()
  (sort (mapcar #'file-namestring
                (directory (merge-pathnames "data/*.csv" *project-root*)))
        #'string<))

(defun registered-inputs ()
  (sort (remove-duplicates
         (loop for command in (security.registry:analyzers)
               append (security.registry:command-inputs command))
         :test #'string=)
        #'string<))

(defun asdf-components (system)
  "Component base names of SYSTEM, mirroring the files ASDF will load."
  (sort (mapcar #'asdf:component-name
                (asdf:component-children (asdf:find-system system)))
        #'string<))

(defun command-words (prefix text)
  "Lowercase command words that follow PREFIX in TEXT."
  (let ((result nil)
        (step (length prefix))
        (length (length text))
        (start 0))
    (loop
      (let ((found (search prefix text :start2 start)))
        (unless found (return))
        (let* ((from (+ found step))
               (to (or (position-if
                        (lambda (character)
                          (not (or (char<= #\a character #\z)
                                   (char= character #\-))))
                        text :start from)
                       length))
               (token (subseq text from to)))
          (when (plusp (length token))
            (push token result)))
        (setf start (+ found step))))
    (nreverse result)))

(defun known-command-words ()
  ;; APPEND, not MAPCAN: the registry's alias lists must not be spliced.
  (remove-duplicates
   (loop for command in (security.registry:commands)
         append (append (list (security.registry:command-name command))
                        (security.registry:command-aliases command)))
   :test #'string=))

(defun workflow-text ()
  (file-text ".github/workflows/ci.yml"))

(defun workflow-command-words ()
  ;; Only real invocations: the bare phrase "run.lisp" elsewhere in the
  ;; workflow (a lint path list) must not be mistaken for a command line.
  (remove-duplicates
   (append (command-words "bin/security-tools " (workflow-text))
           (command-words "sbcl --script run.lisp " (workflow-text)))
   :test #'string=))

(defun lisp-text-files ()
  "Tracked text that must describe the project as Common Lisp only."
  (append (mapcar (lambda (name) (concatenate 'string "src/" name ".lisp"))
                  (source-files "src"))
          (mapcar (lambda (name) (concatenate 'string "test/" name ".lisp"))
                  (remove "coherence-test" (source-files "test")
                          :test #'string=))
          (list "README.md" "CHANGELOG.md" "SECURITY.md" "run.lisp" "build.lisp"
                "security-tools.asd")))

(defun non-lisp-references ()
  "Every (file . word) pair where a foreign runtime is still mentioned."
  (let ((words '("clojure" "babashka" "clj-kondo" "clojure-lsp" "bb.edn"
                 "deps.edn" "leiningen" "nbb"))
        (found nil))
    (dolist (name (lisp-text-files) found)
      (let ((text (string-downcase (file-text name))))
        (dolist (word words)
          (when (search word text)
            (push (cons name word) found)))))))

;;; Registry ------------------------------------------------------------------
(deftest registry-shape
  (is-equal (length (security.registry:commands)) 16)
  (is-equal (length (security.registry:analyzers)) 12)
  (is-equal (remove-duplicates (security.registry:command-names) :test #'string=)
            (security.registry:command-names)))

(deftest registry-categories
  (is-equal (length (remove-if (lambda (command)
                                 (eq :iam-pam
                                     (security.registry:command-category command)))
                               (security.registry:analyzers)))
            6)
  (is-equal (length (remove-if (lambda (command)
                                 (eq :generic
                                     (security.registry:command-category command)))
                               (security.registry:analyzers)))
            6)
  (is-equal (sort (mapcar #'security.registry:command-name
                          (security.registry:analyzers))
                  #'string<)
            (sort (list "identities" "federation" "proofs" "secrets" "tailnet" "pam"
                        "prioritize" "triage" "classify" "tickets" "match" "summarize")
                  #'string<)))

(deftest registry-entries-are-complete
  (dolist (command (security.registry:commands))
    (let ((name (security.registry:command-name command)))
      (is (string= name (subseq (security.registry:command-usage command)
                                 0 (min (length name)
                                        (length (security.registry:command-usage command))))))
      (is (plusp (length (security.registry:command-summary command))))
      (is (eq command (security.registry:command-by-name name)))
      (dolist (alias (security.registry:command-aliases command))
        (is (eq command (security.registry:command-by-name alias)))))))

(deftest registry-arity
  (dolist (command (security.registry:commands))
    (let ((required (security.registry:command-arity command)))
      (is (security.registry:command-arity-ok-p command (make-list required)))
      (is (not (security.registry:command-arity-ok-p
                command (make-list (1+ (security.registry:command-max-arity command))))))
      (when (plusp required)
        (is (not (security.registry:command-arity-ok-p
                  command (make-list (1- required)))))))))

(deftest registry-analyzers-have-functions
  (dolist (command (security.registry:analyzers))
    (is (fboundp (security.registry:command-function command)))))

(deftest registry-csv-report
  (let* ((csv (security.registry:commands->csv))
         (rows (read-csv-rows csv)))
    (is-equal (length rows) 17)
    (is-equal (first rows) '("name" "category" "kind" "arity" "usage" "inputs"
                              "output" "summary"))
    (is-equal (mapcar #'first (rest rows)) (security.registry:command-names))))

;;; Data and module boundaries ------------------------------------------------
(deftest sample-data-matches-registry
  (is-equal (registered-inputs) (data-files))
  (dolist (file (registered-inputs))
    (is (probe-file (merge-pathnames (concatenate 'string "data/" file)
                                      *project-root*)))))

(deftest asdf-components-match-source-tree
  (is-equal (source-files "src") (asdf-components "security-tools"))
  ;; run-tests.lisp is a script, not a component: it quits, so loading it as
  ;; part of the system would end the image.
  (is-equal (remove "run-tests" (source-files "test") :test #'string=)
            (asdf-components "security-tools/test"))
  (is (member "run-tests" (source-files "test") :test #'string=))
  (is-equal (length (source-files "src")) 17))

(deftest packages-are-defined
  (dolist (package-name '(:security.core :security.iam :security.registry
                          :security.identity :security.federation :security.proofs
                          :security.secrets :security.tailnet :security.pam
                          :security.prioritizer :security.summarizer :security.triage
                          :security.classifier :security.tickets :security.matcher
                          :security-tools))
    (is (find-package package-name))))

(deftest no-foreign-scaffolding
  "The root holds exactly the deliberate files; the two source trees must
exist as directories; and nothing from another runtime is left behind."
  (let* ((entries (mapcar (lambda (p) (file-namestring p))
                          (uiop:directory-files *project-root*)))
         (kept (sort entries #'string<))
         (expected (sort (copy-list '(".gitattributes" ".gitignore" "CHANGELOG.md"
                                      "CNAME" "LICENSE" "README.md" "SECURITY.md"
                                      "build.lisp" "run.lisp" "security-tools.asd"))
                         #'string<)))
    (is-equal kept expected)
    (is-equal (length (directory (merge-pathnames "*.asd" *project-root*))) 1)
    (is (uiop:directory-exists-p (merge-pathnames "site/" *project-root*)))
    (is (uiop:directory-exists-p (merge-pathnames "docs/" *project-root*)))
    (dolist (banned '("package.json" "package-lock.json" "wrangler.jsonc"
                      "_headers" "_redirects" "node_modules" "public"
                      "llms-full.txt" "index.html" "blog.html"))
      (is (null (probe-file (merge-pathnames banned *project-root*)))))))

(deftest readme-covers-every-command
  (let ((readme (file-text "README.md")))
    (dolist (command (security.registry:analyzers))
      (let ((name (security.registry:command-name command)))
        (is (search (concatenate 'string "security-tools " name) readme))
        (is (search (concatenate 'string "run.lisp " name) readme))))))

(deftest readme-covers-registry-commands
  (let ((readme (file-text "README.md")))
    (dolist (command (security.registry:commands))
      (is (search (security.registry:command-name command) readme)))))

(deftest readme-documents-every-module
  (let ((readme (file-text "README.md")))
    (dolist (name (source-files "src"))
      (is (search (concatenate 'string name ".lisp") readme)))
    (dolist (name (source-files "test"))
      (is (search (concatenate 'string name ".lisp") readme)))))

(deftest changelog-records-this-version
  (let* ((changelog (file-text "CHANGELOG.md"))
         (heading (concatenate 'string "## [" security.registry:+version+ "]")))
    (is (search heading changelog))))

(deftest changelog-links-every-version
  (let* ((changelog (file-text "CHANGELOG.md"))
         (headings '())
         (start 0))
    (loop for mark = (search "## [" changelog :start2 start)
          while mark do
      (let* ((name-start (+ mark 4))
             (line-end (or (position #\Newline changelog :start name-start)
                           (length changelog)))
             (name-end (position #\] changelog :start name-start :end line-end)))
        (when name-end
          (push (subseq changelog name-start name-end) headings))
        (setf start line-end)))
    (is (plusp (length headings)))
    (dolist (version headings)
      (is (search (concatenate 'string "[" version "]:") changelog)))))

(deftest version-agrees-everywhere
  (is-equal (asdf:component-version (asdf:find-system "security-tools"))
            security.registry:+version+)
  (is (search security.registry:+version+ (file-text "README.md"))))

;;; CI workflow ---------------------------------------------------------------
(deftest workflow-invokes-only-registered-commands
  (let ((words (workflow-command-words)))
    (dolist (word words)
      (is (member word (known-command-words) :test #'string=)))
    (is (member "demo" words :test #'string=))
    (is (member "commands" words :test #'string=))))

(deftest workflow-runs-the-suite
  (let ((workflow (workflow-text)))
    (is (search "sbcl --script test/run-tests.lisp" workflow))
    (is (search "sbcl --script run.lisp demo" workflow))))

(deftest no-stale-runtime-references
  (is-equal (non-lisp-references) nil))

;;; CLI surface ---------------------------------------------------------------
(defmacro with-output (&body body)
  "Run BODY, capturing standard output; return (values result text)."
  `(let ((*standard-output* (make-string-output-stream)))
     (let ((result (progn ,@body)))
       (values result (get-output-stream-string *standard-output*)))))

;;; CLI surface ---------------------------------------------------------------
(defmacro with-output (&body body)
  "Run BODY, capturing standard output; return (values result text)."
  `(let ((*standard-output* (make-string-output-stream)))
     (let ((result (progn ,@body)))
       (values result (get-output-stream-string *standard-output*)))))

(deftest cli-help-lists-every-command
  (multiple-value-bind (code usage) (with-output (security-tools:dispatch (list "help")))
    (is-equal code 0)
    (dolist (command (security.registry:commands))
      (is (search (security.registry:command-name command) usage)))))

(deftest cli-version-and-aliases
  (dolist (arguments (list (list "version") (list "--version") (list "-V")))
    (multiple-value-bind (code printed) (with-output (security-tools:dispatch arguments))
      (is-equal code 0)
      (is (search security.registry:+version+ printed))))
  (dolist (arguments (list (list "--help") (list "-h")))
    (multiple-value-bind (code usage) (with-output (security-tools:dispatch arguments))
      (is-equal code 0)
      (is (search "Usage: security-tools" usage)))))

(deftest cli-rejects-bad-arguments
  (is-equal (security-tools:dispatch nil) 1)
  (is-equal (security-tools:dispatch (list "nonsense")) 1)
  (is-equal (security-tools:dispatch (list "demo")) 1)
  (dolist (command (security.registry:commands))
    (unless (zerop (security.registry:command-arity command))
      (is-equal (security-tools:dispatch (list (security.registry:command-name command))) 1))))

(deftest cli-every-analyzer-runs-on-its-sample
  (dolist (command (security.registry:analyzers))
    (let ((name (security.registry:command-name command))
          (output (merge-pathnames (format nil "coherence-~a.out"
                                           (security.registry:command-name command))
                                   #p"/tmp/")))
      (unwind-protect
           (multiple-value-bind (code text)
               (with-output
                 (security-tools:dispatch
                  (cons name
                        (append (security.registry:command-input-paths
                                 command (merge-pathnames "data/" *project-root*))
                                (list (namestring output))))))
             (is-equal code 0)
             (when (eq :summary (security.registry:command-kind command))
               (is (search ":input_rows" text)))
             (when (eq :rows (security.registry:command-kind command))
               (is (plusp (length (uiop:read-file-string output)))))
             (is (probe-file output)))
        (ignore-errors (delete-file output))))))
