;;;; src/identity.lisp
(in-package :security.identity)

(defun audit-identity (row &key duplicate-ids)
  "Audit one identity's lifecycle, ownership, MFA, and credential-age evidence."
  (let* ((active (string= (lower-case (row-get row :status)) "active"))
         (kind (lower-case (row-get row :kind)))
         (human (string= kind "human"))
         (privileged (truthy-p (row-get row :privileged)))
         (mfa (truthy-p (row-get row :mfa)))
         (identity-id (text (row-get row :identity_id)))
         (last-active (numeric-at row :last_active_days))
         (credential-age (numeric-at row :credential_age_days))
         (findings nil))
    (flet ((finding (risk reason)
             (setf findings (add-finding findings risk reason))))
      (when (blank-p identity-id)
        (finding "high" "Identity identifier is missing"))
      (when (and (not (blank-p identity-id))
                 (member identity-id duplicate-ids :test #'string=))
        (finding "high" "Duplicate identity identifier indicates an inventory collision"))
      (unless (member kind '("human" "service" "machine" "bot" "workload")
                   :test #'string=)
        (finding "medium" "Identity kind is missing or unrecognized"))
      (when (blank-p (row-get row :owner))
        (finding "high" "Identity has no accountable owner for access decisions"))
      (when (blank-p (row-get row :source))
        (finding "high" "Authoritative identity source is missing"))
      (if active
          (progn
            (when (and privileged (not mfa))
            (finding "critical"
                     "Privileged identity lacks phishing-resistant MFA evidence"))
            (when (and human (not privileged) (not mfa))
              (finding "high" "Human identity lacks MFA evidence"))
            (when (and (not human) (not mfa))
              (finding "medium" "Workload identity has no attestation or MFA evidence"))
            (unless last-active
              (finding "medium" "Last activity is unknown for an active identity"))
            (when (and last-active (minusp last-active))
              (finding "medium" "Last activity value is invalid"))
            (when (and last-active (>= last-active 181d0))
              (finding "high"
                       (format nil "Identity inactive for ~a days"
            (fixed last-active 0))))
            (when (and last-active (>= last-active 91d0) (< last-active 181d0))
              (finding "medium"
                       (format nil "Identity inactive for ~a days"
                               (fixed last-active 0))))
            (unless credential-age
              (finding "medium" "Credential age is unknown"))
            (when (and credential-age (>= credential-age 366d0))
              (finding "high" "Credential older than 365 days"))
            (when (and credential-age (>= credential-age 181d0)
            (< credential-age 366d0))
              (finding "medium" "Credential older than 180 days")))
          (progn
            (when privileged
              (finding "medium" "Inactive identity retains a privileged entitlement flag"))
            (finding "low"
                     (format nil "Identity status is ~a; verify revocation evidence"
                             (if (blank-p (row-get row :status))
            "unknown"
            (lower-case (row-get row :status)))))))
      (audit-row row findings
                 :clean-reason "Identity lifecycle evidence is within policy"))))

(defun audit-identities (rows)
  "Audit identity ROWS with deterministic collision evidence."
  (let ((ids (remove-if #'blank-p
                         (mapcar (lambda (row) (text (row-get row :identity_id)))
                                 rows))))
    (let ((duplicates (mapcar #'car (repeated-values ids))))
      (mapcar (lambda (row) (audit-identity row :duplicate-ids duplicates))
              rows))))
