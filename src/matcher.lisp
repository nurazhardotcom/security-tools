;;;; src/matcher.lisp
(in-package :security.matcher)

(defun role-score (job-tokens role)
  "Return role id, rounded overlap score, and matched keywords."
  (let* ((role-keywords (tokens (row-get role :keywords)))
         (role-title-tokens (tokens (row-get role :role_title)))
         (job-set (remove-duplicates job-tokens :test #'string=))
         (matched (remove-if-not (lambda (token)
                                   (member token job-tokens :test #'string=))
                                 role-keywords))
         (keyword-overlap (if role-keywords
                              (/ (coerce (length matched) 'double-float)
                                 (length role-keywords))
                              0d0))
         (title-overlap (if job-set
                            (/ (coerce (count-if
                                        (lambda (token)
                                          (member token role-title-tokens
                                                  :test #'string=)) job-set)
                                       'double-float)
                               (length job-set))
                            0d0)))
    (row-assoc nil :role_id (row-get role :role_id)
               :score (round2 (clamp 0d0 1d0 (+ (* 0.7d0 keyword-overlap)
                                                (* 0.3d0 title-overlap))))
               :matched matched)))

(defun best-match (job-tokens roles)
  "Return the best score and top three alternatives as two values.
Equal scores break ties alphabetically by role id."
  (let* ((scored (mapcar (lambda (role) (role-score job-tokens role)) roles))
         (sorted (stable-sort
                  (copy-list scored)
                  (lambda (left right)
                    (let ((a (row-get left :score)) (b (row-get right :score)))
                      (if (= a b)
                          (string< (text (row-get left :role_id))
                                   (text (row-get right :role_id)))
                          (> a b)))))))
    (values (first sorted) (subseq (rest sorted) 0 (min 3 (length (rest sorted)))))))

(defun match-job (roles job)
  (multiple-value-bind (best alternatives)
      (best-match (tokens (row-get job :title)) roles)
    (if (null best)
        (row-assoc job :best_role "none" :score "0.00" :confidence "weak"
                   :matched_keywords "" :alternatives "")
        (let ((score (row-get best :score)))
          (row-assoc
           job :best_role (row-get best :role_id) :score (fixed score)
           :confidence (cond ((>= score 0.6d0) "strong")
                             ((>= score 0.3d0) "moderate") (t "weak"))
           :matched_keywords (string-join " " (row-get best :matched))
           :alternatives
           (string-join "; "
                        (mapcar (lambda (alternative)
                                  (format nil "~a (~a)"
                                          (text (row-get alternative :role_id))
                                          (fixed (row-get alternative :score))))
                                alternatives)))))))

(defun match-all (roles jobs)
  (mapcar (lambda (job) (match-job roles job)) jobs))
