;;;; src/packages.lisp
;;;;
;;;; Package boundaries mirror the module boundaries in src/: core is CSV and
;;;; ordered rows, security.iam is shared evidence policy, one package per
;;;; analyzer, security.registry is the command table, security-tools is the CLI.
(defpackage :security.core
  (:use :cl)
  (:export :row :row-p :make-row :row-entries :row-get :row-assoc :row=
           :text :blank-p :lower-case :clamp :round2 :to-double :fixed
           :read-csv-rows :field->csv :rows->csv :csv->maps :maps->csv
           :read-csv-file :write-text-file :string-join :tokens
           :frequency-alist :distinct-count :row-compare))

(defpackage :security.iam
  (:use :cl :security.core)
  (:export :risk-rank :risk-max :truthy-p :wildcard-p :wildcard-selector-p :production-p
           :numeric-at :list-items :repeated-values :add-finding
           :highest-risk :action-for-risk :audit-row))

(defpackage :security.identity
  (:use :cl :security.core :security.iam)
  (:export :audit-identity :audit-identities))

(defpackage :security.federation
  (:use :cl :security.core :security.iam)
  (:export :audit-connection :audit-federation))

(defpackage :security.proofs
  (:use :cl :security.core :security.iam)
  (:export :audit-credential :audit-proofs))

(defpackage :security.secrets
  (:use :cl :security.core :security.iam)
  (:export :audit-secret :audit-secrets))

(defpackage :security.tailnet
  (:use :cl :security.core :security.iam)
  (:export :audit-grant :audit-tailnet))

(defpackage :security.pam
  (:use :cl :security.core :security.iam)
  (:export :audit-request :audit-pam))

(defpackage :security.prioritizer
  (:use :cl :security.core)
  (:export :score-finding :priority-band :prioritize))

(defpackage :security.summarizer
  (:use :cl :security.core)
  (:export :by-system :duplicates :orphaned :unused :per-owner
           :summarize :summary->edn :summary-flags))

(defpackage :security.triage
  (:use :cl :security.core)
  (:export :triage-row :triage))

(defpackage :security.classifier
  (:use :cl :security.core)
  (:export :classify-request :classify))

(defpackage :security.tickets
  (:use :cl :security.core)
  (:export :ticket :generate-tickets))

(defpackage :security.matcher
  (:use :cl :security.core)
  (:export :role-score :best-match :match-job :match-all))

(defpackage :security.registry
  (:use :cl :security.core)
  (:export :+version+ :+project+
           :command :command-p :command-name :command-category :command-kind
           :command-summary :command-usage :command-inputs :command-arity
           :command-max-arity :command-output :command-function :command-aliases
           :commands :analyzers :categories :category-label :command-by-name
           :command-names :command-alias-p :command-input-paths
           :command-output-path :command-flags-path :command-arity-ok-p
           :commands->rows :commands->csv :run-demo :samples-root))

(defpackage :security-tools
  (:use :cl)
  (:export :main :dispatch :run-command :print-usage))
