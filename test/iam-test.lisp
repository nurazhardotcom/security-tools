;;;; test/iam-test.lisp
(in-package :security-tools/test)

;;; Shared IAM/PAM audit primitives -----------------------------------------
(deftest iam-core-policy-helpers
  (is (ic:truthy-p "fido2"))
  (is (ic:truthy-p "REQUIRED"))
  (is (not (ic:truthy-p "no")))
  (is (not (ic:truthy-p "unknown")))
  (is (ic:wildcard-p "*"))
  (is (ic:wildcard-p "0.0.0.0/0"))
  (is (not (ic:wildcard-p "group:eng")))
  (is (ic:production-p "prod"))
  (is (ic:production-p "Production"))
  (is (not (ic:production-p "staging")))
  (is-equal (ic:numeric-at (alist-row '((:days . "12.5"))) :days) 12.5d0)
  (is (null (ic:numeric-at (alist-row '((:days . "bad"))) :days)))
  (is-equal (ic:list-items "Group:Eng, group:eng tag:prod") '("group:eng" "tag:prod"))
  (is (equal (ic:repeated-values '("b" "a" "b" "c" "a" "b")) '(("a" . 2) ("b" . 3))))
  (let ((result (ic:audit-row
                 (alist-row '((:id . "x")))
                 (list (cons "medium" "first") (cons "critical" "second")))))
    (is-equal (field result :risk_level) "critical")
    (is-equal (field result :action) "remediate-now")
    (is-equal (field result :reason) "first; second")))

;;; Identity lifecycle -------------------------------------------------------
(defun identity-fixture (&rest overrides)
  (apply #'row-assoc
         (alist-row '((:identity_id . "ID-1") (:display_name . "Alice")
                      (:kind . "human") (:status . "active") (:mfa . "fido2")
                      (:privileged . "no") (:owner . "alice.owner")
                      (:last_active_days . "2") (:credential_age_days . "30")
                      (:source . "idp")))
         overrides))

(deftest identity-clean-and-privileged
  (is-equal (field (idn:audit-identity (identity-fixture)) :risk_level) "none")
  (let ((row (idn:audit-identity
              (identity-fixture :privileged "yes" :mfa "no"))))
    (is-equal (field row :risk_level) "critical")
    (is (search "phishing-resistant" (field row :reason))))
  (let ((row (idn:audit-identity
              (identity-fixture :owner "" :credential_age_days "400"))))
    (is-equal (field row :risk_level) "high")
    (is (search "accountable owner" (field row :reason)))
    (is (search "Credential older" (field row :reason)))))

(deftest identity-collisions-and-inactive-status
  (let* ((rows (list (identity-fixture)
                     (identity-fixture :display_name "Copy")))
         (out (idn:audit-identities rows)))
    (is-equal (fields out :risk_level) '("high" "high"))
    (is (search "inventory collision" (field (first out) :reason))))
  (let ((row (idn:audit-identity
              (identity-fixture :status "disabled" :privileged "yes"))))
    (is-equal (field row :risk_level) "medium")
    (is (search "retains a privileged" (field row :reason)))))

(deftest identity-sample-end-to-end
  (let ((rows (idn:audit-identities (sample "data/identities.csv"))))
    (is-equal (fields rows :risk_level)
              '("none" "critical" "critical" "high" "none" "critical"))
    (is-equal (fields rows :identity_id)
              '("ID-1001" "ID-1002" "ID-1003" "ID-1004" "ID-1005" "ID-1006"))
    (is (every #'row= rows (idn:audit-identities (sample "data/identities.csv"))))))

;;; Federation assurance -----------------------------------------------------
(defun connection-fixture (&rest overrides)
  (apply #'row-assoc
         (alist-row '((:connection_id . "SSO-1") (:name . "Workforce")
                      (:protocol . "oidc") (:domains . "example.com")
                      (:mfa . "required") (:enforced . "yes")
                      (:signing . "RS256") (:certificate_days . "180")
                      (:break_glass . "no") (:status . "active")
                      (:last_tested_days . "7") (:owner . "iam")))
         overrides))

(deftest federation-signing-and-mfa
  (is-equal (field (fed:audit-connection (connection-fixture)) :risk_level) "none")
  (let ((row (fed:audit-connection (connection-fixture :signing "rsa-sha1"))))
    (is-equal (field row :risk_level) "critical"))
  (let ((row (fed:audit-connection
              (connection-fixture :mfa "no" :enforced "no"))))
    (is-equal (field row :risk_level) "high")
    (is (search "local bypass" (field row :reason))))
  (let ((row (fed:audit-connection
              (connection-fixture :break_glass "yes" :mfa "no"))))
    (is-equal (field row :risk_level) "critical")))

(deftest federation-duplicate-routing-domain
  (let* ((rows (list (connection-fixture)
                     (connection-fixture :connection_id "SSO-2"
                                         :name "Partner"
                                         :domains "EXAMPLE.com")))
         (out (fed:audit-federation rows)))
    (is-equal (fields out :risk_level) '("high" "high"))
    (is (search "multiple connections" (field (first out) :reason))))
  (let ((row (fed:audit-connection
              (connection-fixture :certificate_days "-1" :mfa "yes"))))
    (is (search "certificate is expired" (field row :reason)))))

(deftest federation-sample-end-to-end
  (is-equal (fields (fed:audit-federation (sample "data/federation.csv")) :risk_level)
            '("high" "critical" "high" "critical" "low")))

;;; Privacy credentials ------------------------------------------------------
(defun credential-fixture (&rest overrides)
  (apply #'row-assoc
         (alist-row '((:credential_id . "CRED-1") (:holder . "alice")
                      (:issuer . "https://id.example") (:credential_type . "upass")
                      (:proof . "bbs+") (:bound_key . "did:key:alice")
                      (:audience . "https://vault.example") (:issued_days . "5")
                      (:expires_in_days . "30") (:status . "active")
                      (:replay_protection . "yes")))
         overrides))

(deftest credential-proof-and-binding
  (is-equal (field (pr:audit-credential (credential-fixture)) :risk_level) "none")
  (let ((row (pr:audit-credential (credential-fixture :proof "none"))))
    (is-equal (field row :risk_level) "critical")
    (is (search "Proof scheme" (field row :reason))))
  (let ((row (pr:audit-credential (credential-fixture :bound_key ""))))
    (is-equal (field row :risk_level) "high"))
  (let ((row (pr:audit-credential
              (credential-fixture :audience "*" :replay_protection "no"))))
    (is-equal (field row :risk_level) "high")))

(deftest credential-expiry-and-revocation
  (let ((row (pr:audit-credential (credential-fixture :expires_in_days "-1"))))
    (is-equal (field row :risk_level) "high"))
  (let ((row (pr:audit-credential (credential-fixture :status "revoked"))))
    (is-equal (field row :risk_level) "low"))
  (let* ((rows (list (credential-fixture) (credential-fixture :holder "bob")))
         (out (pr:audit-proofs rows)))
    (is-equal (fields out :risk_level) '("high" "high"))
    (is (search "inventory collision" (field (first out) :reason)))))

(deftest credential-sample-end-to-end
  (is-equal (fields (pr:audit-proofs (sample "data/credentials.csv")) :risk_level)
            '("none" "critical" "high" "critical" "medium")))

;;; Secrets and leases -------------------------------------------------------
(defun secret-fixture (&rest overrides)
  (apply #'row-assoc
         (alist-row '((:secret_id . "SEC-1") (:name . "db")
                      (:scope . "/app/db") (:environment . "production")
                      (:owner . "platform") (:kind . "static")
                      (:age_days . "30") (:rotated_days . "10")
                      (:last_used_days . "1") (:lease_hours . "0")
                      (:consumers . "app") (:status . "active")))
         overrides))

(deftest secret-static-rotation-and-ownership
  (is-equal (field (sec:audit-secret (secret-fixture)) :risk_level) "none")
  (let ((row (sec:audit-secret (secret-fixture :rotated_days "400"))))
    (is-equal (field row :risk_level) "critical"))
  (let ((row (sec:audit-secret (secret-fixture :owner "" :consumers ""))))
    (is-equal (field row :risk_level) "high")
    (is (search "orphaned credentials" (field row :reason))))
  (let ((row (sec:audit-secret (secret-fixture :last_used_days "150"))))
    (is-equal (field row :risk_level) "medium")))

(deftest secret-dynamic-lease-and-revocation
  (let ((row (sec:audit-secret
              (secret-fixture :kind "dynamic" :lease_hours ""))))
    (is-equal (field row :risk_level) "critical")
    (is (search "bounded lease" (field row :reason))))
  (let ((row (sec:audit-secret
              (secret-fixture :kind "dynamic" :lease_hours "48"))))
    (is-equal (field row :risk_level) "high"))
  (let ((row (sec:audit-secret (secret-fixture :status "revoked"))))
    (is-equal (field row :risk_level) "low")))

(deftest secret-sample-end-to-end
  (is-equal (fields (sec:audit-secrets (sample "data/secrets.csv")) :risk_level)
            '("medium" "critical" "low" "critical" "medium" "low")))

;;; Tailnet ACL boundary -----------------------------------------------------
(defun grant-fixture (&rest overrides)
  (apply #'row-assoc
         (alist-row '((:grant_id . "ACL-1") (:src . "group:eng")
                      (:dst . "tag:staging") (:acl_action . "accept")
                      (:ports . "443") (:users . "group:eng") (:tags . "")
                      (:mfa . "yes") (:expires_days . "90")
                      (:owner . "platform")
                      (:justification . "Deploy preview access")
                      (:status . "active")))
         overrides))

(deftest tailnet-clean-deny-and-privileged-port
  (is-equal (field (tn:audit-grant (grant-fixture)) :risk_level) "none")
  (is-equal (field (tn:audit-grant (grant-fixture :acl_action "deny")) :risk_level)
            "none")
  (let ((row (tn:audit-grant
              (grant-fixture :ports "5432" :mfa "no" :expires_days "90"))))
    (is-equal (field row :risk_level) "critical")
    (is (search "Privileged port" (field row :reason)))))

(deftest tailnet-any-to-any-and-standing-access
  (let ((row (tn:audit-grant
              (grant-fixture :src "*" :dst "*" :ports "*" :expires_days "0"))))
    (is-equal (field row :risk_level) "critical")
    (is (search "any-to-any" (field row :reason)))
    (is (search "standing access" (field row :reason))))
  (let ((row (tn:audit-grant (grant-fixture :status "expired"))))
    (is-equal (field row :risk_level) "low")))

(deftest tailnet-sample-end-to-end
  (is-equal (fields (tn:audit-tailnet (sample "data/tailnet.csv")) :risk_level)
            '("none" "critical" "high" "none" "low")))

;;; JIT PAM grants and session evidence --------------------------------------
(defun pam-fixture (&rest overrides)
  (apply #'row-assoc
         (alist-row '((:request_id . "PAM-1") (:principal . "alice")
                      (:target . "db-prod-01") (:protocol . "ssh")
                      (:privilege . "read-only") (:approver . "dba-lead")
                      (:requested_hours . "4") (:approved_hours . "4")
                      (:expires_in_hours . "3") (:mfa . "required")
                      (:session_recorded . "yes") (:status . "active")
                      (:ticket . "CHG-1")
                      (:justification . "Quarterly reporting access")))
         overrides))

(deftest pam-clean-expired-and-approval-boundary
  (is-equal (field (pam:audit-request (pam-fixture)) :risk_level) "none")
  (let ((row (pam:audit-request
              (pam-fixture :status "active" :expires_in_hours "-1"))))
    (is-equal (field row :risk_level) "high"))
  (let ((row (pam:audit-request
              (pam-fixture :requested_hours "4" :approved_hours "8"))))
    (is-equal (field row :risk_level) "high")
    (is (search "exceeds requested" (field row :reason))))
  (is-equal (field (pam:audit-request (pam-fixture :status "ended")) :risk_level)
            "low"))

(deftest pam-privilege-session-and-concurrency
  (let ((row (pam:audit-request
              (pam-fixture :privilege "root" :mfa "no"
                           :session_recorded "no"))))
    (is-equal (field row :risk_level) "critical")
    (is (search "recording evidence" (field row :reason))))
  (let* ((rows (list (pam-fixture)
                     (pam-fixture :request_id "PAM-2")))
         (out (pam:audit-pam rows)))
    (is-equal (fields out :risk_level) '("high" "high"))
    (is (search "concurrent JIT grants" (field (first out) :reason))))
  (let ((row (pam:audit-request (pam-fixture :target "*" :approver ""))))
    (is-equal (field row :risk_level) "high")
    (is (search "unbounded" (field row :reason)))
    (is (search "no approver" (field row :reason)))))

(deftest pam-sample-end-to-end
  (is-equal (fields (pam:audit-pam (sample "data/pam.csv")) :risk_level)
            '("none" "critical" "high" "critical" "low" "critical")))

;;; Stable report contract ---------------------------------------------------
(deftest iam-output-contract
  (let* ((input (sample "data/identities.csv"))
         (output (idn:audit-identities input)))
    (is-equal (mapcar (lambda (row) (mapcar #'car (row-entries row)))
                       (subseq output 0 1))
              (list (append (mapcar #'car (row-entries (first input)))
                            '(:risk_level :action :reason))))
    (is (search "risk_level" (maps->csv output)))
    (is (search "remediate-now" (maps->csv output)))))
