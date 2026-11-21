;;;; pdpa.lisp — the PDPA Singapore gate, backed by the local pdpa-sg engine.
;;;;
;;;; The engine is resolved through ASDF's source registry
;;;; (~/.config/common-lisp/source-registry.conf.d/50-pdpa-sg.conf points at
;;;; /var/home/nurazhar/pdpa-sg/lisp), so the checkout is shared, not vendored.
(in-package #:nurazhar.site)

(defvar *pdpa-package* nil)

(defun pdpa-engine ()
  "Load and return the PDPA-SG package, or NIL when the engine is unavailable."
  (or *pdpa-package*
      (handler-case
          (progn
            (asdf:load-system "pdpa-sg")
            (setf *pdpa-package* (find-package :pdpa-sg)))
        (error (e)
          (format *error-output* "pdpa-sg unavailable: ~A~%" e)
          nil))))

(defun %pdpa-call (name &rest args)
  (apply (symbol-function (find-symbol name :pdpa-sg)) args))

(defun %finding (plist key &rest fallbacks)
  (or (getf plist key)
      (loop for k in fallbacks thereis (getf plist k))))

(defun %severity-name (severity)
  (string-upcase (string severity)))

(defun %post-paths (slug)
  "The files the gate scans: one post when SLUG is given, else every post."
  (if slug
      (let ((direct (repo-file (cat *src-dir* "/" slug)))
            (with-md (repo-file (cat *src-dir* "/" slug ".md"))))
        (cond ((file-exists-p direct) (list direct))
              ((file-exists-p with-md) (list with-md))
              (t nil)))
      (sort (remove-if-not (lambda (p) (string-equal (pathname-type p) "md"))
                           (uiop:directory-files (repo-file (cat *src-dir* "/"))))
            #'string< :key #'namestring)))

(defun gate-pdpa-scan (&optional slug)
  "Scan posts for PII and secrets. Returns 0 when clean, 1 on critical or high.
Fails closed when the engine cannot be loaded: a skipped security gate must
never read as a pass."
  (let* ((paths (%post-paths slug)))
    (when (null paths)
      (format t "❌ File not found: ~A (expected a .md filename or public slug)~%" slug)
      (return-from gate-pdpa-scan 1))
    (let ((engine (pdpa-engine)))
      (unless engine
        (format t "❌ PDPA scan BLOCKED — pdpa-sg engine unavailable~%")
        (return-from gate-pdpa-scan 1))
      (let ((findings '()))
        (dolist (path paths)
          (let* ((result (%pdpa-call "SCAN-FILE" (namestring path) nil))
                 (hits (getf result :findings)))
            (dolist (hit hits)
              (push (list (or (%finding hit :severity) :low)
                          (%finding hit :path :file) 
                          (or (%finding hit :line) 1)
                          (or (%finding hit :label :message :rule-label) "finding"))
                    findings))))
        (setf findings (nreverse findings))
        (let* ((counts (list :critical 0 :high 0 :medium 0 :low 0))
               (ordered findings))
          (dolist (f findings)
            (incf (getf counts (car f))))
          (format t "~%🛡️  PDPA SG Compliance Scan~%")
          (format t "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━~%")
          (if slug
              (format t "  Scanning: ~A~%" (namestring (first paths)))
              (format t "  Scanning: all .md files~%"))
          (format t "  Findings: critical=~D high=~D medium=~D low=~D~%"
                  (getf counts :critical) (getf counts :high)
                  (getf counts :medium) (getf counts :low))
          (format t "~%")
          (dolist (f ordered)
            (format t "  [~A] ~A:~D — ~A~%"
                    (%severity-name (first f)) (second f) (third f) (fourth f)))
          (when ordered (format t "~%"))
          (if (and (zerop (getf counts :critical)) (zerop (getf counts :high)))
              (progn
                (format t "  ✅ PDPA scan passed — no critical or high findings~%")
                (format t "~%")
                0)
              (progn
                (format t "  ❌ PDPA scan BLOCKED — fix findings above before publishing~%")
                (format t "     Remove the PII or secret from the post.~%")
                (format t "~%")
                1)))))))
