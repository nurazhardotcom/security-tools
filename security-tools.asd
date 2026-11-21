;;;; security-tools.asd
(asdf:defsystem "security-tools"
  :description "Deterministic security automation assistants for SBCL."
  :author "security-tools contributors"
  :license "MIT"
  :version "2.1.0"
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
               (:file "cli"))
  :build-operation "program-op"
  :build-pathname "bin/security-tools"
  :entry-point "security-tools:main"
  :in-order-to ((test-op (test-op "security-tools/test"))))

(asdf:defsystem "security-tools/test"
  :description "Tests for security-tools."
  :depends-on ("security-tools")
  :serial t
  :pathname "test"
  :components ((:file "framework")
               (:file "tools-test")
               (:file "iam-test"))
  :perform (asdf:test-op (operation component)
             (declare (ignore operation component))
             (unless (uiop:symbol-call :security-tools/test :run-tests)
               (error "security-tools test suite failed"))))
