;;;; security-tools.asd
(asdf:defsystem "security-tools"
  :description "Deterministic IAM, PAM, and security analyzers for SBCL."
  :long-description "A single-repository, zero-dependency toolkit of twelve
deterministic analyzers for IAM and PAM practitioners: identity lifecycle,
federation trust, credential proofs, secret and lease hygiene, mesh ACL
boundaries, just-in-time privilege, access review, vulnerability priority,
finding triage, request classification, policy tickets, and role matching.  One
command registry (src/registry.lisp) defines the CLI, the help text, the report
catalog, and the bundled sample for every command."
  :author "security-tools contributors"
  :license "MIT"
  :version "2.2.0"
  :homepage "https://github.com/nurazhardotcom/security-tools"
  :bug-tracker "https://github.com/nurazhardotcom/security-tools/issues"
  :source-control (:git "https://github.com/nurazhardotcom/security-tools")
  :serial t
  :pathname "src"
  :components ((:file "packages")
               (:file "core")
               (:file "iam-core")
               (:file "prioritizer")
               (:file "summarizer")
               (:file "triage")
               (:file "classifier")
               (:file "tickets")
               (:file "matcher")
               (:file "identity")
               (:file "federation")
               (:file "proofs")
               (:file "secrets")
               (:file "tailnet")
               (:file "pam")
               (:file "registry")
               (:file "cli"))
  :build-operation "program-op"
  :build-pathname "bin/security-tools"
  :entry-point "security-tools:main"
  :in-order-to ((test-op (test-op "security-tools/test"))))

(asdf:defsystem "security-tools/test"
  :description "Tests for security-tools and for the published site."
  :depends-on ("security-tools" "security-tools/site")
  :serial t
  :pathname "test"
  :components ((:file "framework")
               (:file "tools-test")
               (:file "iam-test")
               (:file "coherence-test")
               (:file "site-test"))
  :perform (asdf:test-op (operation component)
             (declare (ignore operation component))
             (unless (uiop:symbol-call :security-tools/test :run-tests)
               (error "security-tools test suite failed"))))

(asdf:defsystem "security-tools/site"
  :description "nurazhar.com static site generator: markdown -> HTML -> docs/."
  :version "2.0.0"
  :author "Nur Azhar"
  :licence "MIT"
  :depends-on ("uiop")
  :serial t
  :pathname "site/src"
  :components ((:file "package")
               (:file "matcher")
               (:file "json")
               (:file "util")
               (:file "html")
               (:file "markdown")
               (:file "templates")
               (:file "feeds")
               (:file "build")))

(asdf:defsystem "security-tools/site-gates"
  :description "Content gates for nurazhar.com."
  :depends-on ("security-tools/site")
  :serial t
  :pathname "site/gates"
  :components ((:file "validate-post")
               (:file "links")
               (:file "dates")
               (:file "neutral")
               (:file "ip-leak")
               (:file "pdpa")
               (:file "spellcheck")
               (:file "aggregate")
               (:file "doctor")))
