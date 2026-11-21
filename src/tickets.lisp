;;;; src/tickets.lisp
(in-package :security.tickets)

(defparameter *priorities*
  '(("critical" . "P1") ("high" . "P2") ("medium" . "P3") ("low" . "P4")))
(defparameter *due-days* '(("critical" . 7) ("high" . 14) ("medium" . 30) ("low" . 45)))
(defparameter *acceptance-criteria*
  '("Evidence of control review is recorded and dated"
    "Deviations or exceptions are documented and approved"
    "Access review results are attached before closure"))

(defun ticket (policy)
  "Generate one policy-review ticket, including its multiline description."
  (let ((risk (lower-case (row-get policy :risk_level)))
        (control (text (row-get policy :control)))
        (description (text (row-get policy :description)))
        (source (text (row-get policy :source))))
    (row-assoc
     policy
     :ticket_id (format nil "POL-~a" (text (row-get policy :policy_id)))
     :ticket_title (format nil "[POLICY REVIEW] ~a" (text (row-get policy :title)))
     :description
     (string-join (string #\Newline)
                  (append (list (format nil "Control: ~a" control)
                                (format nil "Description: ~a" description)
                                "Acceptance criteria:")
                          (mapcar (lambda (item) (format nil "- ~a" item))
                                  *acceptance-criteria*)
                          (list (format nil "Source: ~a" source))))
     :priority (or (cdr (assoc risk *priorities* :test #'string=)) "P3")
     :due_days (or (cdr (assoc risk *due-days* :test #'string=)) 30)
     :assignee (row-get policy :owner))))

(defun generate-tickets (policies)
  (mapcar #'ticket policies))
