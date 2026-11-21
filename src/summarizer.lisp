;;;; src/summarizer.lisp
(in-package :security.summarizer)

(defconstant +unused-threshold-days+ 90)

(defun by-system (rows)
  (make-row (frequency-alist (mapcar (lambda (row) (row-get row :system)) rows))))

(defun per-owner (rows)
  (make-row
   (frequency-alist
    (loop for row in rows
          for owner = (row-get row :owner)
          unless (blank-p owner) collect owner))))

(defun duplicates (rows)
  (let ((groups nil))
    (dolist (row rows)
      (let* ((key (list (row-get row :user) (row-get row :system)
                        (row-get row :permission)))
             (group (assoc key groups :test #'equal)))
        (if group
            (push row (cdr group))
            (setf groups (nconc groups (list (cons key (list row))))))))
    (let ((result
            (loop for (key . group) in groups
                  when (> (length group) 1)
                    collect (row-assoc nil
                                       :user (first key)
                                       :system (second key)
                                       :permission (third key)
                                       :occurrences (length group)))))
      (stable-sort
       result
       (lambda (left right)
         (let ((a (row-get left :occurrences)) (b (row-get right :occurrences)))
           (cond ((> a b) t) ((< a b) nil)
                 (t (eq (row-compare left right '(:user :system)) t)))))))))

(defun sort-access-rows (rows)
  (stable-sort (copy-list rows)
               (lambda (left right)
                 (eq (row-compare left right '(:user :system :permission)) t))))

(defun orphaned (rows)
  (sort-access-rows (remove-if-not (lambda (row) (blank-p (row-get row :owner)))
                                   rows)))

(defun unused (rows)
  "Return two values: stale access rows and rows with unknown last use."
  (let ((unused nil) (unknown nil))
    (dolist (row rows)
      (let ((days (to-double (row-get row :last_used_days))))
        (cond ((and days (> days +unused-threshold-days+)) (push row unused))
              ((null days) (push row unknown)))))
    (values (sort-access-rows (nreverse unused))
            (sort-access-rows (nreverse unknown)))))

(defun summarize (rows)
  (multiple-value-bind (unused unknown) (unused rows)
    (row-assoc
     nil
     :input_rows (length rows)
     :unique_users (distinct-count (mapcar (lambda (row) (row-get row :user)) rows))
     :unique_systems (distinct-count (mapcar (lambda (row) (row-get row :system)) rows))
     :unique_permissions (distinct-count
                          (mapcar (lambda (row) (row-get row :permission)) rows))
     :grants_per_system (by-system rows)
     :grants_per_owner (per-owner rows)
     :duplicate_grants (duplicates rows)
     :orphaned_access (orphaned rows)
     :unused_access_over_90d unused
     :usage_unknown unknown)))

(defun %write-edn (value out)
  (cond
    ((eq value t) (write-string "true" out))
    ((security.core:row-p value)
     (write-char #\{ out)
     (loop for (key . item) in (security.core:row-entries value)
           for first = t then nil
           unless first do (write-string ", " out)
           do (if (keywordp key)
                  (progn (write-char #\: out)
                         (write-string (string-downcase (symbol-name key)) out))
                  (%write-edn key out))
              (write-char #\Space out)
              (%write-edn item out))
     (write-char #\} out))
    ((stringp value)
     (write-char #\" out)
     (loop for character across value
           do (case character
                (#\Newline (write-string "\\n" out))
                (#\Return (write-string "\\r" out))
                (#\Tab (write-string "\\t" out))
                (#\Backspace (write-string "\\b" out))
                (#\Page (write-string "\\f" out))
                (#\" (write-string "\\\"" out))
                (#\\ (write-string "\\\\" out))
                (otherwise
                 (if (< (char-code character) 32)
                     (format out "\\u~4,'0X" (char-code character))
                     (write-char character out)))))
     (write-char #\" out))
    ((listp value)
     (write-char #\[ out)
     (loop for item in value for first = t then nil
           unless first do (write-char #\Space out)
           do (%write-edn item out))
     (write-char #\] out))
    ((keywordp value)
     (write-char #\: out) (write-string (string-downcase (symbol-name value)) out))
    ((numberp value) (princ value out))
    (t (error "Cannot serialize ~s to EDN" value))))

(defun summary->edn (summary)
  "Serialize a summary with deterministic keys, vectors, quoting, and EDN NIL."
  (with-output-to-string (out) (%write-edn summary out)))

(defun summary-flags (summary)
  "Flagged access rows in report order: duplicate grants, orphaned access,
unused access over 90 days, and usage unknown.  This is the optional CSV that
`summarize` writes beside its EDN report."
  (append (row-get summary :duplicate_grants)
            (row-get summary :orphaned_access)
            (row-get summary :unused_access_over_90d)
            (row-get summary :usage_unknown)))
