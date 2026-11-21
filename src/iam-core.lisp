;;;; src/iam-core.lisp
(in-package :security.iam)

(defparameter *risk-order*
  '(("none" . 0) ("low" . 1) ("medium" . 2) ("high" . 3) ("critical" . 4)))

(defun risk-rank (risk)
  "Numeric severity for RISK, treating unknown values as high (fail closed)."
  (let ((entry (assoc (lower-case risk) *risk-order* :test #'string=)))
    (if entry (cdr entry) 3)))

(defun risk-max (left right)
  "Return the more severe risk level."
  (if (>= (risk-rank left) (risk-rank right)) (lower-case left) (lower-case right)))

(defun truthy-p (value)
  "True only for explicit affirmative policy/evidence values."
  (member (string-trim '(#\Space #\Tab #\Newline #\Return #\Page)
                        (lower-case value))
          '("yes" "true" "1" "y" "on" "enabled" "enforced" "required"
          "passkey" "webauthn" "fido2" "hardware" "zk" "bbs+" "schnorr")
          :test #'string=))

(defun wildcard-p (value)
  "True for an unbounded selector value."
  (member (string-trim '(#\Space #\Tab #\Newline #\Return #\Page)
                        (lower-case value))
          '("*" "any" "all" "0.0.0.0/0" "::/0") :test #'string=))

(defun wildcard-selector-p (value)
  "True when VALUE or any of its selector items is unbounded."
  (or (wildcard-p value) (some #'wildcard-p (list-items value))))

(defun production-p (value)
  (member (string-trim '(#\Space #\Tab #\Newline #\Return #\Page)
                        (lower-case value))
          '("prod" "production" "prd" "live") :test #'string=))

(defun numeric-at (row key)
  "Finite number at KEY, or NIL when absent or invalid."
  (to-double (row-get row key)))

(defun list-items (value)
  "Split comma/semicolon/whitespace-delimited selectors into lowercase items."
  (let ((items nil) (item (make-string-output-stream)) (seen nil))
    (labels ((finish ()
              (let ((word (string-trim '(#\Space #\Tab #\Newline #\Return #\Page)
                                        (string-downcase
                                         (get-output-stream-string item)))))
          (unless (or (blank-p word) (member word seen :test #'string=))
            (push word items)
            (push word seen)))))
  (loop for character across (text value)
        if (member character '(#\Space #\Tab #\Newline #\Return #\Page #\, #\;))
          do (finish)
        else do (write-char character item))
    (finish)
    (nreverse items))))

(defun repeated-values (values &optional (minimum 2))
  "Return sorted values occurring at least MINIMUM times."
  (remove-if (lambda (entry) (< (cdr entry) minimum)) (frequency-alist values)))

(defun add-finding (findings risk reason)
  "Append one evidence item without duplicating an identical risk/reason pair."
  (if (find-if (lambda (finding)
                 (and (string= (car finding) risk)
                      (string= (cdr finding) reason)))
               findings)
      findings
      (append findings (list (cons risk reason)))))

(defun highest-risk (findings)
  (reduce #'risk-max findings :key #'car :initial-value "none"))

(defun action-for-risk (risk)
  (cond ((string= risk "critical") "remediate-now")
        ((string= risk "high") "remediate")
        ((string= risk "medium") "review")
        ((string= risk "low") "monitor")
        (t "none")))

(defun audit-row (row findings &key (clean-reason "No policy exceptions detected"))
  "Attach stable severity, action, and ordered evidence to an input ROW."
  (let ((risk (highest-risk findings)))
    (row-assoc
     row :risk_level risk :action (action-for-risk risk)
     :reason (if findings
                 (string-join "; " (mapcar #'cdr findings))
                 clean-reason))))
