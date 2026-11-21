;;;; src/classifier.lisp
(in-package :security.classifier)

(defparameter *risk-keywords*
  '("root" "admin" "administrator" "superuser" "sysadmin" "sa"
    "all" "wildcard" "*" "grant" "prod" "production" "domain-admin"))
(defparameter *approval-keywords*
  '("ticket" "incident" "change" "rfc" "story" "task" "cab" "emergency"))
(defparameter *read-keywords*
  '("read" "readonly" "read-only" "list" "get" "view" "select" "monitor"))
(defconstant +max-duration-days+ 90)
(defconstant +min-justification-chars+ 15)

(defun member-token-p (token tokens)
  (member token tokens :test #'string=))

(defun overlapping-p (left right)
  (some (lambda (token) (member-token-p token right)) left))

(defun classify-request (request)
  "Classify one request; duration, justification, and privilege rules take precedence."
  (let* ((all-tokens (append (tokens (row-get request :role))
                             (tokens (row-get request :privilege))))
         (justification (string-trim '(#\Space #\Tab #\Newline #\Return #\Page)
                                    (text (row-get request :justification))))
         (justification-tokens (tokens justification))
         (duration (or (to-double (row-get request :duration_days)) 0d0))
         (has-risk (overlapping-p all-tokens *risk-keywords*))
         (has-read (overlapping-p all-tokens *read-keywords*))
         (has-approval (overlapping-p justification-tokens *approval-keywords*))
         (emergency (string= (lower-case (row-get request :emergency)) "yes")))
    (flet ((answer (decision risk reason)
             (row-assoc request :decision decision :risk_level risk :reason reason)))
      (cond
        ((> duration +max-duration-days+)
         (answer "deny" "high"
                 (format nil "Duration ~a days exceeds policy limit of ~d days"
                         (fixed duration 0) +max-duration-days+)))
        ((< (length justification) +min-justification-chars+)
         (answer "escalate" "high"
                 "Justification is missing or insufficient for privileged access"))
        (has-risk
         (cond ((and emergency has-approval)
                (answer "approve" "high"
                        "Privileged access with emergency break-glass ticket"))
               (emergency
                (answer "escalate" "high"
                        "Emergency privileged access requires approver sign-off"))
               ((> duration 7d0)
                (answer "escalate" "high" "Elevated privilege requested beyond 7 days"))
               (t (answer "escalate" "high"
                          "Elevated privilege requires approver sign-off"))))
        (has-read (answer "approve" "low" "Read-only access, no elevated privilege"))
        (t (answer "approve" "medium"
                   "Standard access with justification, no elevated privilege"))))))

(defun classify (requests)
  (mapcar #'classify-request requests))
