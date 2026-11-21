;;;; test/framework.lisp
(defpackage :security-tools/test
  (:use :cl :security.core)
  (:local-nicknames (:p :security.prioritizer)
                    (:s :security.summarizer)
                    (:tr :security.triage)
                    (:c :security.classifier)
                    (:ti :security.tickets)
                    (:m :security.matcher)
                    (:ic :security.iam)
                    (:idn :security.identity)
                    (:fed :security.federation)
                    (:pr :security.proofs)
                    (:sec :security.secrets)
                    (:tn :security.tailnet)
                    (:pam :security.pam))
  (:export :deftest :is :is-equal :testing :run-tests))

(in-package :security-tools/test)

(defvar *tests* nil)
(defvar *assertion-count* 0)
(defvar *failure-count* 0)
(defvar *current-test* nil)

(defparameter *project-root*
  (uiop:pathname-directory-pathname (asdf:system-source-file "security-tools")))

(defun sample (name)
  (read-csv-file (merge-pathnames name *project-root*)))

(defun alist-row (entries) (make-row entries))
(defun field (row key) (row-get row key))
(defun fields (rows key) (mapcar (lambda (row) (field row key)) rows))
(defun lines (&rest strings) (string-join (string #\Newline) strings))
(defun triple (row) (list (field row :user) (field row :system) (field row :permission)))
(defun same-value-p (actual expected)
  "Row and sequence comparisons with cross-type numeric equality."
  (cond ((and (row-p actual) (row-p expected)) (row= actual expected))
        ((and (listp actual) (listp expected))
         (and (= (length actual) (length expected))
              (every #'same-value-p actual expected)))
        ((and (numberp actual) (numberp expected)) (= actual expected))
        (t (equal actual expected))))

(defun record (passed form &optional condition expected actual)
  (incf *assertion-count*)
  (unless passed
    (incf *failure-count*)
    (format t "~%FAIL ~a~%  ~s~%" *current-test* form)
    (when condition (format t "  Error: ~a~%" condition))
    (when (and (not condition) expected)
      (format t "  Expected: ~s~%  Actual:   ~s~%" expected actual)))
  (and passed t))

(defmacro is-equal (actual expected)
  `(handler-case
       (let ((value ,actual) (wanted ,expected))
         (record (same-value-p value wanted)
                 '(is-equal ,actual ,expected) nil wanted value))
     (error (condition)
       (record nil '(is-equal ,actual ,expected) condition))))

(defmacro is (form)
  `(handler-case (record ,form ',form)
     (error (condition) (record nil ',form condition))))

(defmacro testing (description &body forms)
  (declare (ignore description)) `(progn ,@forms))

(defmacro deftest (name &body forms)
  `(progn
     (defun ,name () ,@forms)
     (setf *tests* (remove ',name *tests*))
     (push ',name *tests*)
     ',name))

(defun run-tests ()
  "Run every registered native test, print a summary, and return true if green."
  (let ((*assertion-count* 0) (*failure-count* 0))
    (format t "Running ~d tests...~%" (length *tests*))
    (dolist (name (reverse *tests*))
      (let ((*current-test* name))
        (handler-case (funcall name)
          (error (condition) (record nil `(uncaught-error ,name) condition)))))
    (format t "~&~d tests, ~d assertions, ~d failures.~%"
            (length *tests*) *assertion-count* *failure-count*)
    (values (and (plusp (length *tests*)) (zerop *failure-count*))
            *failure-count*)))
