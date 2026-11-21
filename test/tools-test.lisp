;;;; test/tools-test.lisp
(in-package :security-tools/test)

;;; Shared CSV and data helpers ------------------------------------------------
(deftest read-csv-rows-plain
  (is-equal (read-csv-rows (lines "a,b,c" "1,2,3")) '(("a" "b" "c") ("1" "2" "3")))
  (is-equal (read-csv-rows (format nil "a,b~%")) '(("a" "b")))
  (is-equal (read-csv-rows (format nil "a~%")) '(("a"))))

(deftest read-csv-rows-quoting
  (is-equal (read-csv-rows "\"a,b\",c") '(("a,b" "c")))
  (is-equal (read-csv-rows "\"c\"\"d\",e") '(("c\"d" "e")))
  (is-equal (read-csv-rows (lines "\"line1" "line2\",x")) (list (list (lines "line1" "line2") "x")))
  (is-equal (read-csv-rows (format nil "a,b~c~%c,d" #\Return)) '(("a" "b") ("c" "d")))
  (is-equal (read-csv-rows (format nil "\"a~cb\"" #\Return))
            (list (list (format nil "a~cb" #\Return))))
  (is-equal (read-csv-rows (format nil "\"a~c~%b\",c" #\Return))
            (list (list (format nil "a~c~%b" #\Return) "c"))))

(deftest read-csv-rows-lenient
  (is-equal (read-csv-rows "") nil)
  (is-equal (read-csv-rows nil) nil)
  (is-equal (read-csv-rows (lines "a,b" "" "c,d" "")) '(("a" "b") ("c" "d")))
  (is-equal (read-csv-rows "\"abc") '(("abc")))
  (is-equal (read-csv-rows " a ,b ") '((" a " "b ")))
  (is-equal (read-csv-rows "\"\"") '(("")))
  (is-equal (read-csv-rows "\"last\",x") '(("last" "x")))
  (is-equal (read-csv-rows ",") '(("" ""))))

(deftest rows->csv-and-back
  (is-equal (rows->csv '(("a,b" "c\"d"))) "\"a,b\",\"c\"\"d\"")
  (is-equal (rows->csv '(("a" "b") ("1" "2"))) (lines "a,b" "1,2"))
  (let ((rows (list (list "a,b" "c" (lines "d" "e")) '("x" "y" "z"))))
    (is-equal (read-csv-rows (rows->csv rows)) rows)))

(deftest csv->maps-basics
  (is-equal (csv->maps (lines "u,s" "1,x" "2,y"))
            (list (alist-row '((:u . "1") (:s . "x")))
                  (alist-row '((:u . "2") (:s . "y")))))
  (is-equal (csv->maps (format nil " a ,b~%")) nil)
  (is-equal (csv->maps "") nil))

(deftest maps->csv-basics
  (is-equal (maps->csv (list (alist-row '((:a . "1") (:b . "2")))
                            (alist-row '((:a . "3") (:b . "4")))))
            (lines "a,b" "1,2" "3,4"))
  (is-equal (maps->csv (list (alist-row '((:a . "1") (:b . "2")))
                            (alist-row '((:a . "4") (:c . "5")))))
            (lines "a,b,c" "1,2," "4,,5"))
  (is-equal (maps->csv (list (alist-row '((:a . "1,2"))))) (lines "a" "\"1,2\""))
  (is-equal (maps->csv nil) "")
  (let ((rows (list (alist-row '((:a . "x,y") (:b . "1")))
                    (alist-row '((:a . "q\"r") (:b . "2"))))))
    (is-equal (csv->maps (maps->csv rows)) rows)))

(deftest helpers
  (is-equal (to-double "3.5") 3.5d0)
  (is-equal (to-double 5) 5d0)
  (is-equal (to-double "1.25e2") 125d0)
  (is-equal (to-double ".5") 0.5d0)
  (is-equal (to-double "-.5") -0.5d0)
  (is (null (to-double "1e309")))
  (is (null (to-double "abc")))
  (is (null (to-double "1.2 garbage")))
  (is (null (to-double "")))
  (is (null (to-double nil)))
  (is-equal (lower-case "FOO") "foo")
  (is-equal (clamp 0 10 3) 3)
  (is-equal (clamp 0 10 -2) 0)
  (is-equal (clamp 0 10 42) 10)
  (is-equal (round2 7.125d0) 7.13d0)
  (is (blank-p "")) (is (blank-p nil)) (is (not (blank-p "x")))
  (let* ((row (alist-row '((:a . "1") (:b . "2"))))
         (new (row-assoc row :b "3" :c "4")))
    (is-equal (field row :b) "2")
    (is-equal new (alist-row '((:a . "1") (:b . "3") (:c . "4"))))))

;;; Vulnerability prioritizer --------------------------------------------------
(defparameter *base-finding*
  (alist-row '((:cve . "CVE-2026-0001") (:cvss . "9.8") (:severity . "critical")
               (:exploit_poc . "yes") (:asset_criticality . "critical")
               (:exposure . "internet"))))

(deftest score-finding-weights
  (is-equal (p:score-finding *base-finding*) 9.9d0)
  (is-equal (p:score-finding
             (alist-row '((:cvss . "7.5") (:severity . "high")
                          (:asset_criticality . "high") (:exploit_poc . "no")
                          (:exposure . "internal")))) 7.13d0)
  (is-equal (p:score-finding
             (alist-row '((:cvss . "4.3") (:severity . "low")
                          (:asset_criticality . "low") (:exploit_poc . "no")
                          (:exposure . "limited")))) 3.53d0)
  (is-equal (p:score-finding
             (alist-row '((:cvss . "8.0") (:severity . "whatever")
                          (:asset_criticality . "weird") (:exploit_poc . "?")
                          (:exposure . "?")))) 6.5d0)
  (is-equal (p:score-finding
             (alist-row '((:cvss . "") (:severity . "critical")
                          (:asset_criticality . "critical") (:exploit_poc . "yes")
                          (:exposure . "internet")))) 5d0)
  (is-equal (p:score-finding (row-assoc *base-finding* :severity "CRITICAL")) 9.9d0))

(deftest priority-bands
  (is-equal (p:priority-band 8d0) "critical")
  (is-equal (p:priority-band 9.9d0) "critical")
  (is-equal (p:priority-band 6.5d0) "high")
  (is-equal (p:priority-band 4d0) "medium")
  (is-equal (p:priority-band 3.99d0) "low")
  (is-equal (p:priority-band 0d0) "low"))

(deftest prioritize-sorts-and-attaches
  (let* ((low (row-assoc *base-finding* :cve "A" :cvss "2.0" :severity "low"
                         :asset_criticality "low" :exploit_poc "no" :exposure "none"))
         (high (row-assoc *base-finding* :cve "B" :cvss "9.0"))
         (a (p:score-finding low)) (b (p:score-finding high))
         (out (p:prioritize (list low high))))
    (is-equal (fields out :cve) '("B" "A"))
    (is-equal (field (first out) :score) (fixed b))
    (is-equal (field (second out) :score) (fixed a))
    (is-equal (field (first out) :priority) "critical")
    (is-equal (field (second out) :priority) "low")
    (is-equal (field (first out) :due_in_days) 7)
    (is-equal (field (second out) :due_in_days) 60)
    (is (search "critical" (field (first out) :rationale)))))

(deftest prioritizer-sample-end-to-end
  (let ((out (p:prioritize (sample "data/vulns.csv"))))
    (is-equal (fields out :cve)
              '("CVE-2026-0001" "CVE-2026-0006" "CVE-2026-0005" "CVE-2026-0002"
                "CVE-2026-0003" "CVE-2026-0004"))
    (loop for (a b) on out while b
          do (is (>= (to-double (field a :score)) (to-double (field b :score)))))))

;;; Access review summarizer ---------------------------------------------------
(defparameter *sample-access* (sample "data/access_reviews.csv"))

(deftest by-system
  (is-equal (s:by-system *sample-access*)
            (alist-row '(("CI" . 2) ("CRM" . 2) ("ERP" . 3) ("HR" . 1) ("VPN" . 1)))))

(deftest duplicates
  (is-equal (s:duplicates *sample-access*)
            (list (alist-row '((:user . "alice") (:system . "ERP")
                               (:permission . "finance_full") (:occurrences . 2))))))

(deftest orphaned
  (is-equal (mapcar #'triple (s:orphaned *sample-access*))
            '(("bob" "VPN" "admin_vpn") ("dave" "CRM" "read_only"))))

(deftest unused
  (multiple-value-bind (unused unknown) (s:unused *sample-access*)
    (is-equal (fields unused :user) '("carol" "dave" "heidi"))
    (is-equal unknown nil))
  (multiple-value-bind (unused unknown)
      (s:unused (cons (alist-row '((:user . "unknown") (:system . "CRM")
                                   (:permission . "view") (:last_used_days . "n/a")))
                      *sample-access*))
    (is (= (length unused) 3))
    (is-equal (fields unknown :user) '("unknown"))))

(deftest per-owner
  (is-equal (s:per-owner *sample-access*)
            (alist-row '(("finance-ops" . 3) ("hr-team" . 1) ("platform" . 2) ("sales" . 1)))))

(deftest summarize-complete
  (let ((summary (s:summarize *sample-access*)))
    (is-equal (field summary :input_rows) 9)
    (is-equal (field summary :unique_users) 8)
    (is-equal (field summary :unique_systems) 5)
    (is-equal (field summary :unique_permissions) 6)
    (is (= (length (field summary :duplicate_grants)) 1))
    (is (= (length (field summary :orphaned_access)) 2))
    (is (= (length (field summary :unused_access_over_90d)) 3))
    (is (= (length (field summary :usage_unknown)) 0)))
  (let ((report (s:summary->edn (s:summarize *sample-access*))))
    (is (search "{:input_rows 9, :unique_users 8" report))
    (is (search ":grants_per_system {\"CI\" 2" report))
    (is (search ":duplicate_grants [{:user \"alice\"" report))
    (is (search ":usage_unknown []}" report))
    (is-equal report (s:summary->edn (s:summarize *sample-access*)))))

(deftest summarize-empty
  (let ((summary (s:summarize nil)))
    (is-equal (field summary :input_rows) 0)
    (is-equal (field summary :grants_per_system) (make-row))
    (is-equal (field summary :duplicate_grants) nil))
  ;; EDN uses backslash escapes, not literal CSV newlines/control characters.
  (let ((report (s:summary->edn
                 (alist-row (list
                             (cons :message
                                   (format nil "a~%b~c\"~c~c"
                                           #\Tab #\\ #\Return)))))))
    (is (search (coerce '(#\a #\\ #\n #\b #\\ #\t #\\ #\"
                          #\\ #\\ #\\ #\r) 'string) report))))

;;; Findings triage ------------------------------------------------------------
(defun finding-row (&rest overrides)
  (tr:triage-row
   (apply #'row-assoc
          (alist-row '((:finding_id . "F-1") (:title . "t") (:severity . "")
                       (:cvss . ""))) overrides)))

(deftest resolved
  (let ((row (finding-row :status "resolved")))
    (is-equal (field row :action) "auto-close")
    (is-equal (field row :priority) "P5")
    (is-equal (field row :due_hours) 0)))

(deftest critical-severity
  (let ((row (finding-row :severity "critical" :cvss "5.0")))
    (is-equal (field row :action) "escalate")
    (is-equal (field row :priority) "P1")
    (is-equal (field row :due_hours) 24)))

(deftest high-cvss
  (let ((row (finding-row :severity "medium" :cvss "9.1")))
    (is-equal (field row :action) "escalate")
    (is-equal (field row :due_hours) 24)
    (is (search "9.1" (field row :reason)))))

(deftest high-on-critical-asset
  (let ((row (finding-row :severity "high" :asset_criticality "critical")))
    (is-equal (field row :action) "escalate")
    (is-equal (field row :priority) "P1")
    (is-equal (field row :due_hours) 48)))

(deftest high-on-other-asset
  (let ((row (finding-row :severity "high" :asset_criticality "high")))
    (is-equal (field row :action) "assign")
    (is-equal (field row :priority) "P2")
    (is-equal (field row :due_hours) 72)))

(deftest aging-medium
  (let ((row (finding-row :severity "medium" :age_days "75")))
    (is-equal (field row :action) "reassign")
    (is-equal (field row :priority) "P3")
    (is-equal (field row :due_hours) 168)));

(deftest fresh-medium
  (let ((row (finding-row :severity "medium" :age_days "15")))
    (is-equal (field row :action) "assign")
    (is-equal (field row :priority) "P3")
    (is-equal (field row :due_hours) 336)))

(deftest low
  (let ((row (finding-row :severity "low")))
    (is-equal (field row :action) "snooze")
    (is-equal (field row :priority) "P5")))

(deftest unknown-severity
  (let ((row (finding-row)))
    (is-equal (field row :action) "review")
    (is-equal (field row :priority) "P4")
    (is-equal (field row :due_hours) 720))
  (let ((out (tr:triage (sample "data/findings.csv"))))
    (is-equal (fields out :action)
              '("escalate" "assign" "reassign" "snooze" "escalate" "auto-close"
                "reassign" "assign"))))

;;; Privileged-access classifier ----------------------------------------------
(defun request-row (&rest overrides)
  (c:classify-request
   (apply #'row-assoc
          (alist-row '((:request_id . "R-1") (:requester . "x") (:role . "user")
                       (:privilege . "") (:justification . "") (:duration_days . "1")
                       (:emergency . "no") (:approver . "boss"))) overrides)))

(deftest too-long-duration-denied
  (let ((row (request-row :privilege "standard access"
                          :justification "Quarterly tasks require it" :duration_days "95")))
    (is-equal (field row :decision) "deny")
    (is-equal (field row :risk_level) "high")
    (is (string= (field row :reason)
                     "Duration 95 days exceeds policy limit of 90 days"))))

(deftest missing-justification-escalated
  (let ((row (request-row :privilege "standard access")))
    (is-equal (field row :decision) "escalate")
    (is-equal (field row :risk_level) "high")))

(deftest short-justification-escalated
  (is-equal (field (request-row :privilege "standard access" :justification "Need it")
                   :decision) "escalate"))

(deftest privileged-request-escalated
  (let ((row (request-row :role "Server Admin" :privilege "root access"
                          :justification "Patching vulnerability CVE-2026-0001")))
    (is-equal (field row :decision) "escalate")
    (is-equal (field row :risk_level) "high")))

(deftest emergency-with-ticket-approved
  (let ((row (request-row :role "Server Admin" :privilege "root access"
                          :justification "Incident I-4410 response" :duration_days "2"
                          :emergency "yes")))
    (is-equal (field row :decision) "approve")
    (is-equal (field row :risk_level) "high")))

(deftest emergency-without-ticket-escalated
  (let ((row (request-row :role "Server Admin" :privilege "root access"
                          :justification "Something is broken on prod" :emergency "yes")))
    (is-equal (field row :decision) "escalate")
    (is-equal (field row :risk_level) "high")))

(deftest long-privileged-request-escalated
  (let ((row (request-row :role "Dev" :privilege "all access on prod"
                          :justification "Weekend deployment automation" :duration_days "10")))
    (is-equal (field row :decision) "escalate")
    (is-equal (field row :risk_level) "high")))

(deftest read-only-approved-low-risk
  (let ((row (request-row :privilege "SELECT read-only"
                          :justification "Quarterly report generation")))
    (is-equal (field row :decision) "approve")
    (is-equal (field row :risk_level) "low"))
  (is-equal (field (request-row :privilege "view logs"
                                :justification "Debugging latency issue") :decision) "approve"))

(deftest standard-request-approved-medium-risk
  (let ((row (request-row :privilege "deploy staging app"
                          :justification "Nightly staging deployment" :role "Developer")))
    (is-equal (field row :decision) "approve")
    (is-equal (field row :risk_level) "medium")))

(deftest risk-keywords-are-lowercased
  (is-equal (field (request-row :privilege "DOMAIN ADMIN rights"
                                :justification "Quarterly password rotation"
                                :duration_days "2") :decision) "escalate"))

;;; Policy tickets -------------------------------------------------------------
(defparameter *sample-policy*
  (alist-row '((:policy_id . "P-1") (:title . "User access reviews") (:control . "AC-1")
               (:description . "Quarterly review of user access, including contractors")
               (:owner . "iam-team") (:risk_level . "high") (:source . "NIST 800-53"))))

(deftest ticket-shape
  (let ((ticket (ti:ticket *sample-policy*)))
    (is-equal (field ticket :ticket_id) "POL-P-1")
    (is-equal (field ticket :ticket_title) "[POLICY REVIEW] User access reviews")
    (is-equal (field ticket :priority) "P2")
    (is-equal (field ticket :due_days) 14)
    (is-equal (field ticket :assignee) "iam-team")))

(deftest description-template
  (let ((body (field (ti:ticket *sample-policy*) :description)))
    (is (search "Control: AC-1" body))
    (is (search "Description: Quarterly review" body))
    (is (search "Acceptance criteria:" body))
    (is (search "- Evidence of control review is recorded and dated" body))
    (is (search "Source: NIST 800-53" body))))

(deftest priority-mapping
  (is-equal (field (ti:ticket (row-assoc *sample-policy* :risk_level "critical")) :priority) "P1")
  (is-equal (field (ti:ticket (row-assoc *sample-policy* :risk_level "high")) :priority) "P2")
  (is-equal (field (ti:ticket (row-assoc *sample-policy* :risk_level "medium")) :priority) "P3")
  (is-equal (field (ti:ticket (row-assoc *sample-policy* :risk_level "low")) :priority) "P4")
  (is-equal (field (ti:ticket (row-assoc *sample-policy* :risk_level "??")) :priority) "P3")
  (is-equal (field (ti:ticket (row-assoc *sample-policy* :risk_level "critical")) :due_days) 7)
  (is-equal (field (ti:ticket (row-assoc *sample-policy* :risk_level "low")) :due_days) 45))

(deftest csv-round-trip-preserves-multiline-description
  (let* ((tickets (ti:generate-tickets (list *sample-policy*)))
         (back (csv->maps (maps->csv tickets))))
    (is-equal (field (first back) :description) (field (first tickets) :description))
    (is-equal (field (first back) :ticket_title) (field (first tickets) :ticket_title))
    (is-equal (field (first back) :policy_id) (field (first tickets) :policy_id))))

;;; IAM/PAM job matching -------------------------------------------------------
(defparameter *roles*
  (list (alist-row '((:role_id . "R-DBA") (:role_title . "database administrator")
                     (:keywords . "dba db sql oracle database admin")))
        (alist-row '((:role_id . "R-ADM") (:role_title . "server administrator")
                     (:keywords . "linux unix server admin root sudo")))
        (alist-row '((:role_id . "R-SEC") (:role_title . "security analyst")
                     (:keywords . "security soc incident siem threat analyst")))
        (alist-row '((:role_id . "R-DEV") (:role_title . "developer")
                     (:keywords . "developer code deploy ci cd app")))
        (alist-row '((:role_id . "R-NET") (:role_title . "network engineer")
                     (:keywords . "network firewall router vlan switch")))
        (alist-row '((:role_id . "R-IA") (:role_title . "identity analyst")
                     (:keywords . "identity iam access review pim pam")))))

(deftest tokens-normalization
  (is-equal (tokens "Linux Server Admin") '("linux" "server" "admin"))
  (is-equal (tokens "") nil)
  (is-equal (tokens nil) nil))

(deftest role-score-basics
  (let ((score (m:role-score (tokens "Database Administrator") (first *roles*))))
    (is-equal (field score :role_id) "R-DBA")
    (is-equal (field score :matched) '("database"))
    (is-equal (field score :score) 0.42d0)))

(deftest exact-match-is-strong
  (let ((job (m:match-job *roles* (alist-row '((:user . "alice")
                                               (:title . "Database Administrator"))))))
    (is-equal (field job :best_role) "R-DBA")
    (is-equal (field job :matched_keywords) "database")
    (is-equal (field job :confidence) "moderate")
    (is-equal (field job :score) "0.42")))

(deftest sample-jobs
  (let ((job (m:match-job *roles* (alist-row '((:user . "bob")
                                               (:title . "Linux Server Admin"))))))
    (is-equal (field job :best_role) "R-ADM")
    (is-equal (field job :matched_keywords) "linux server admin")
    (is-equal (field job :score) "0.45"))
  (let ((job (m:match-job *roles* (alist-row '((:user . "carol")
                                               (:title . "Security Analyst"))))))
    (is-equal (field job :best_role) "R-SEC")
    (is-equal (field job :matched_keywords) "security analyst")
    (is-equal (field job :score) "0.53"))
  (let ((job (m:match-job *roles* (alist-row '((:user . "frank")
                                               (:title . "Identity and Access Management Analyst"))))))
    (is-equal (field job :best_role) "R-IA")
    (is-equal (field job :matched_keywords) "identity access")
    (is-equal (field job :score) "0.35")
    (is-equal (field job :confidence) "moderate"))
  (let ((job (m:match-job *roles* (alist-row '((:user . "dave")
                                               (:title . "Senior Developer"))))))
    (is-equal (field job :best_role) "R-DEV")
    (is-equal (field job :score) "0.27")
    (is-equal (field job :confidence) "weak")))

(deftest alternatives-include-top-3
  (let ((job (m:match-job *roles* (alist-row '((:user . "carol")
                                               (:title . "Security Analyst"))))))
    (is-equal (field job :alternatives) "R-IA (0.15); R-ADM (0.00); R-DBA (0.00)")))

(deftest tie-breaks-alphabetically
  (let* ((roles (list (alist-row '((:role_id . "B") (:role_title . "alpha") (:keywords . "")))
                      (alist-row '((:role_id . "A") (:role_title . "beta") (:keywords . "")))))
         (job (m:match-job roles (alist-row '((:user . "u") (:title . "zzz"))))))
    (is-equal (field job :best_role) "A")
    (is-equal (field job :alternatives) "B (0.00)")))

(deftest no-roles
  (let ((job (m:match-job nil (alist-row '((:user . "u") (:title . "Anything"))))))
    (is-equal (field job :best_role) "none")
    (is-equal (field job :confidence) "weak")))

(deftest empty-title
  (let ((job (m:match-job *roles* (alist-row '((:user . "u") (:title . ""))))))
    (is-equal (field job :confidence) "weak")
    (is-equal (field job :score) "0.00")))

(deftest matcher-sample-end-to-end
  (let ((out (m:match-all (sample "data/roles.csv") (sample "data/jobs.csv"))))
    (is-equal (fields out :best_role)
              '("R-DBA" "R-ADM" "R-SEC" "R-DEV" "R-NET" "R-IA"))
    (is (= (length out) 6))))
