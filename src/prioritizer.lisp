;;;; src/prioritizer.lisp
(in-package :security.prioritizer)

(defparameter *severity-weights*
  '(("critical" . 1d0) ("high" . 0.75d0) ("medium" . 0.5d0) ("low" . 0.25d0)))
(defparameter *criticality-weights*
  '(("critical" . 1d0) ("high" . 0.8d0) ("medium" . 0.6d0)
    ("low" . 0.4d0) ("none" . 0d0)))
(defparameter *exploit-weights*
  '(("yes" . 1d0) ("true" . 1d0) ("no" . 0d0) ("unknown" . 0.4d0)))
(defparameter *exposure-weights*
  '(("internet" . 1d0) ("internal" . 0.6d0) ("limited" . 0.3d0) ("none" . 0d0)))
(defparameter *due-days* '(("critical" . 7) ("high" . 14) ("medium" . 30) ("low" . 60)))

(defun weight-for (table value)
  (or (cdr (assoc (lower-case value) table :test #'string=)) 0.5d0))

(defun score-finding (finding)
  "Compute the deterministic zero-to-ten weighted remediation score."
  (let ((cvss (or (to-double (row-get finding :cvss)) 0d0)))
    (round2 (+ (* cvss 0.5d0)
               (* 2.5d0 (weight-for *severity-weights*
                                    (row-get finding :severity)))
               (* 1.5d0 (weight-for *criticality-weights*
                                    (row-get finding :asset_criticality)))
               (* 0.5d0 (weight-for *exploit-weights*
                                    (row-get finding :exploit_poc)))
               (* 0.5d0 (weight-for *exposure-weights*
                                    (row-get finding :exposure)))))))

(defun priority-band (score)
  (cond ((>= score 8d0) "critical")
        ((>= score 6.5d0) "high")
        ((>= score 4d0) "medium")
        ((>= score 0d0) "low")))

(defun prioritize (findings)
  "Annotate and stably sort findings by descending numeric score."
  (let ((scored
          (mapcar (lambda (finding)
                    (let* ((score (score-finding finding))
                           (band (priority-band score))
                           (formatted (fixed score)))
                      (row-assoc finding
                                 :score formatted
                                 :priority band
                                 :due_in_days (cdr (assoc band *due-days*
                                                         :test #'string=))
                                 :rationale (format nil "weighted score ~a => ~a"
                                                    formatted band))))
                  findings)))
    (stable-sort (copy-list scored) #'>
                 :key (lambda (finding) (to-double (row-get finding :score))))))
