;;;; src/federation.lisp
(in-package :security.federation)

(defun audit-connection (row &key duplicate-domains)
  "Audit one SSO/OIDC/SAML connection without trusting identity-routing defaults."
  (let* ((active (string= (lower-case (row-get row :status)) "active"))
         (protocol (lower-case (row-get row :protocol)))
         (signing (lower-case (row-get row :signing)))
         (certificate-days (numeric-at row :certificate_days))
         (last-tested (numeric-at row :last_tested_days))
         (break-glass (truthy-p (row-get row :break_glass)))
         (weak-signing (or (member signing
                                   '("none" "sha1" "rsa-sha1" "hmac-sha1")
                                   :test #'string=)
                           (blank-p signing)))
         (findings nil))
    (flet ((finding (risk reason)
             (setf findings (add-finding findings risk reason))))
      (unless (member protocol '("oidc" "saml" "ldap") :test #'string=)
        (finding "medium" "Federation protocol is missing or unrecognized"))
      (if (not active)
          (finding "low"
                   "Connection is inactive; verify that routing and trust are revoked")
          (progn
            (when weak-signing
              (finding "critical" "Assertion signing is missing or uses SHA-1"))
            (unless (truthy-p (row-get row :mfa))
              (finding "high" "Connection does not evidence MFA enforcement"))
            (when break-glass
              (finding (if (truthy-p (row-get row :mfa)) "low" "critical")
                       "Break-glass identity path is enabled"))
            (unless (truthy-p (row-get row :enforced))
              (finding "high" "SSO routing is not enforced; local bypass may exist"))
            (when (blank-p (row-get row :domains))
              (finding "high" "Identity routing domains are missing"))
            (when (wildcard-selector-p (row-get row :domains))
              (finding "high" "Identity routing claims an unbounded domain"))
            (unless certificate-days
              (finding (if (string= protocol "saml") "high" "low")
                       "Signing certificate validity is unknown"))
            (when (and certificate-days (minusp certificate-days))
              (finding "high" "Signing certificate is expired"))
            (when (and certificate-days (>= certificate-days 0d0)
            (<= certificate-days 30d0))
            (finding "medium" "Signing certificate expires within 30 days"))
            (unless last-tested
              (finding "medium" "Connection has no recorded validation test"))
            (when (and last-tested (minusp last-tested))
              (finding "medium" "Connection validation age is invalid"))
            (when (and last-tested (>= last-tested 181d0))
              (finding "high" "Connection has not been validated for over 180 days"))
            (when (and last-tested (>= last-tested 91d0)
            (< last-tested 181d0))
            (finding "medium" "Connection has not been validated for over 90 days"))
            (when (blank-p (row-get row :owner))
              (finding "high" "Connection has no accountable owner"))
            (dolist (domain (list-items (row-get row :domains)))
              (when (member domain duplicate-domains :test #'string=)
                (finding "high"
                         (format nil "Routing domain ~a is claimed by multiple connections"
                                 domain))))))
      (audit-row row findings
                 :clean-reason "Federation routing and assurance evidence is within policy"))))

(defun audit-federation (rows)
  "Audit federation ROWS including duplicate routing-domain claims."
  (let ((domains nil))
    (dolist (row rows)
      (setf domains (nconc domains (list-items (row-get row :domains)))))
    (let ((duplicates (mapcar #'car (repeated-values domains))))
      (mapcar (lambda (row)
                (audit-connection row :duplicate-domains duplicates))
              rows))))
