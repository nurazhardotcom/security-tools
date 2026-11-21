;;;; neutral.lisp - content-neutrality gate. Port of scripts/neutral-scan.bb.
;;;;
;;;; Operator directive (absolute): no politics, no race, no religion on the
;;;; public site. Blocklist hits fail; graylist hits warn only.
;;;; Scope is deliberately posts/*.md (the generated INDEX.md / TOPICS.md are
;;;; excluded because they are regenerated from the same posts).
(in-package #:nurazhar.site)

;;; -- Wordlists -------------------------------------------------------------

(defparameter *neutral-blocklist*
  '("(?i)\\brealpolitik\\b"
    "(?i)\\bgeopolitic(s|al)?\\b"
    "(?i)\\bpolitic(s|al|ian|ians)?\\b"
    "(?i)\\bregime(s)?\\b"
    "(?i)\\bpropaganda\\b")
  "Patterns that FAIL the build. Whole-word, case-insensitive.")

(defparameter *neutral-graylist*
  '("(?i)\\belection(s)?\\b"
    "(?i)\\bparliament(ary)?\\b"
    "(?i)\\bminister(s|ial)?\\b"
    "(?i)\\bideolog(y|ical|ies)?\\b"
    "(?i)\\bpartisan\\b"
    "(?i)\\bactivist(s)?\\b"
    "(?i)\\bwar\\b"
    "(?i)\\btribal\\b"
    "(?i)\\breligio(n|us)?\\b")
  "Patterns that WARN only: legitimate non-tribal senses exist.")

(defparameter *neutral-skip-files*
  '("INDEX.md" "TOPICS.md" "POSTS-RISK.md" "for-gemini-session-ses_00b1.md")
  "Generated files whose content duplicates the posts already scanned.")

;;; -- Discovery -------------------------------------------------------------

(defun neutral-relative (pathname)
  (enough-namestring pathname (uiop:ensure-directory-pathname *root*)))

(defun neutral-file-p (rel)
  (let ((path (repo-file rel)))
    (and (probe-file path)
         (not (uiop:directory-exists-p path))
         t)))

(defun neutral-post-file (slug)
  "The named post as a (relative-path . pathname), or NIL. Accepts a .md
filename or a public slug."
  (loop for rel in (list (format nil "~a/~a" *src-dir* slug)
                         (format nil "~a/~a.md" *src-dir* slug))
        when (neutral-file-p rel)
          return (cons rel (repo-file rel))))

(defun neutral-all-targets ()
  "Every post under posts/, as (relative-path . pathname), sorted."
  (let ((dir (repo-file *src-dir*)))
    (sort (loop for file in (walk-files dir)
                for rel = (enough-namestring file dir)
                for name = (file-namestring file)
                when (and (ppcre:scan "\\.md$" rel)
                          (not (member name *neutral-skip-files* :test #'string=))
                          (not (ppcre:scan "^\\." name)))
                  collect (cons rel file))
          #'string< :key #'car)))

;;; -- Scan ------------------------------------------------------------------

(defun neutral-scan-one (rel file)
  "Line hits for one post, as (values fails warns). One entry per matching
pattern, so a line matching two patterns is reported twice."
  (let ((fails '())
        (warns '()))
    (loop for line in (split-lines (read-text file))
          for number from 1
          do (loop for pattern in *neutral-blocklist*
                   when (ppcre:scan pattern line)
                     do (push (format nil "~a:~d: ~a" rel number (trim line)) fails))
             (loop for pattern in *neutral-graylist*
                   when (ppcre:scan pattern line)
                     do (push (format nil "~a:~d: ~a" rel number (trim line)) warns)))
    (values (nreverse fails) (nreverse warns))))

;;; -- Gate ------------------------------------------------------------------

(defun gate-neutral-scan (&optional slug)
  "Scan posts for political / racial / religious signal. Returns the exit code.
SLUG narrows the scan to one post (filename or public slug)."
  (let* ((post-arg (unless (blankp slug) slug))
         (single (and post-arg (neutral-post-file post-arg))))
    (when (and post-arg (null single))
      (format t "❌ File not found: ~a (expected a .md filename or public slug)~%"
              post-arg)
      (return-from gate-neutral-scan 1))
    (let ((targets (if single (list single) (neutral-all-targets)))
          (fails '())
          (warns '()))
      (dolist (entry targets)
        (multiple-value-bind (entry-fails entry-warns)
            (neutral-scan-one (car entry) (cdr entry))
          (setf fails (nconc fails entry-fails)
                warns (nconc warns entry-warns))))
      (dolist (warn warns)
        (format t "⚠️  neutrality graylist: ~a~%" warn))
      (when warns
        (format t "   (~d graylist line(s) — review by eye, not blocking)~%"
                (length warns)))
      (if fails
          (progn
            (format t "❌ Neutrality blocklist hits (no politics/race/religion on nurazhar.com):~%")
            (dolist (fail fails)
              (format t "  - ~a~%" fail))
            1)
          (progn
            (format t "✅ Neutrality clean: ~d post(s) scanned, 0 blocklist hits~%"
                    (length targets))
            0)))))
