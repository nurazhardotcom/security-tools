;;;; doctor.lisp — single-command repo health gate (port of scripts/doctor.bb).
;;;;
;;;; Aggregates the checks an agent must run before committing. Every check is
;;;; independent and prints either `ok` or a human-readable `warn`/`fail` line;
;;;; warns are advisory and --strict turns them into failures.
;;;;
;;;; Ported checks, in the order scripts/doctor.bb runs them:
;;;;   git status clean, live-site publish provenance, tracked-file PII,
;;;;   posts/*.md frontmatter completeness, canonical frontmatter envelopes,
;;;;   hidden drafts absent from docs/, docs/ gitignored.
;;;;
;;;; scripts/drift.clj (drift-live-info, drift-banner, drift-warn3!) is inlined
;;;; below so the gate needs no Babashka process. Exit codes match the script:
;;;; 1 on any failure, 1 on a warning under STRICT, else 0.
(in-package #:nurazhar.site)

(defvar *doctor-strict* nil)
(defvar *doctor-quiet* nil)
(defvar *doctor-failures* 0)
(defvar *doctor-warnings* 0)

(defparameter +doctor-version-url+ "https://nurazhar.com/version.json")

;;; ── Plumbing ─────────────────────────────────────────────────────────────

(defun %doctor-arg-string (arg)
  "Subprocess arguments must be strings; *root* is a pathname."
  (if (stringp arg) arg (namestring arg)))

(defun %doctor-sh (program &rest args)
  "Run PROGRAM with ARGS for its trimmed stdout. Returns (values exit stdout)."
  (multiple-value-bind (out err code)
      (run program (mapcar #'%doctor-arg-string args))
    (declare (ignore err))
    (values code (trim (or out "")))))

(defun %doctor-ok (label)
  (unless *doctor-quiet* (format t "  ok ~A~%" label)))

(defun %doctor-warn-line (label) (format t "  warn ~A~%" label))
(defun %doctor-fail-line (label) (format t "  fail ~A~%" label))

(defun %doctor-info-line (label)
  (unless *doctor-quiet* (format t "    ~A~%" label)))

(defun %doctor-verdict (verdict &optional detail)
  (list :verdict verdict :detail detail))

(defun %doctor-check (label thunk)
  "Run THUNK, report its verdict, and count warns and failures."
  (let* ((result (funcall thunk))
         (verdict (getf result :verdict))
         (detail (or (getf result :detail) "")))
    (case verdict
      (:ok (%doctor-ok label))
      (:warn (%doctor-warn-line label)
             (%doctor-info-line detail)
             (incf *doctor-warnings*))
      (:fail (%doctor-fail-line label)
             (%doctor-info-line detail)
             (incf *doctor-failures*)))
    result))

(defun %doctor-starts-with-p (prefix string)
  (let ((prefix (or prefix ""))
        (string (or string "")))
    (and (<= (length prefix) (length string))
         (string= prefix string :end2 (length prefix)))))

(defun %doctor-regex-group (regex text)
  "First capture group of REGEX in TEXT, or NIL."
  (multiple-value-bind (match groups) (ppcre:scan-to-strings regex (or text ""))
    (declare (ignore match))
    (when groups (aref groups 0))))

(defun %doctor-take (list n)
  (subseq list 0 (min n (length list))))

;;; ── Drift helpers (scripts/drift.clj) ────────────────────────────────────

(defun %doctor-drift-live-info ()
  "(values commit built-at) from the live version.json, or NIL when unreachable."
  (handler-case
      (multiple-value-bind (code body)
          (%doctor-sh "curl" "-sL" "--max-time" "15" +doctor-version-url+)
        (when (zerop code)
          (list :commit (%doctor-regex-group
                         "\"commit\"\\s*:\\s*\"([0-9a-f]{7,40})\"" body)
                :built-at (%doctor-regex-group
                           "\"built_at\"\\s*:\\s*\"([^\"]+)\"" body))))
    (error () nil)))

(defun %doctor-drift-banner (msg)
  (join (list ""
              "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
              "⛔  DRIFT — LOCAL / REMOTE / LIVE OUT OF SYNC"
              msg
              "The ONLY blessed path to live is: bb publish <slug>"
              "Direct wrangler deploys and push-without-publish are BANNED"
              "(AGENTS.md: publish-only doctrine, operator directive 2026-09-17)."
              "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
              "")
        (string #\Newline)))

(defun %doctor-drift-warn3 (lines)
  "Print the drift banner three times (operator requirement)."
  (let ((msg (join lines (string #\Newline))))
    (dotimes (_ 3)
      (format t "~A~%" (%doctor-drift-banner msg)))))

(defun %doctor-epoch (iso)
  "Unix epoch seconds for an ISO-8601 UTC stamp, or NIL when unparseable."
  (multiple-value-bind (match groups)
      (ppcre:scan-to-strings
       "^(\\d{4})-(\\d{2})-(\\d{2})T(\\d{2}):(\\d{2}):(\\d{2})" (or iso ""))
    (declare (ignore match))
    (when groups
      (flet ((n (i) (parse-integer (aref groups i))))
        (- (encode-universal-time (n 5) (n 4) (n 3) (n 2) (n 1) (n 0) 0)
           2208988800)))))

(defun %doctor-minutes->string (minutes)
  ;; Clojure prints the exact ratio (e.g. 524363807/20000); so does SBCL.
  (princ-to-string minutes))

;;; ── Checks ───────────────────────────────────────────────────────────────

(defun %doctor-check-git-clean ()
  (multiple-value-bind (code out)
      (%doctor-sh "git" "-C" *root* "status" "--porcelain")
    (cond
      ((not (zerop code)) (%doctor-verdict :fail "git status failed"))
      ((blankp out) (%doctor-verdict :ok "clean"))
      (t (%doctor-verdict (if *doctor-strict* :fail :warn)
                          (format nil "~D changed entries"
                                  (length (split-lines out))))))))

(defun %doctor-stamp-commit (stamp)
  "The commit field of docs/build.json, or NIL."
  (%doctor-regex-group "\"commit\"\\s*:\\s*\"([0-9a-f]{7,40})\"" stamp))

(defun %doctor-check-live-provenance ()
  "docs/build.json must name this repository at HEAD: the tree is self-proving.
GitHub Pages publishes docs/ on push, so the stamp is the deploy record."
  (let* ((path (repo-file "docs/build.json"))
         (head (trim (sh-out "git" "rev-parse" "--short" "HEAD")))
         (stamp (and (probe-file path) (read-text path)))
         (commit (and stamp (%doctor-stamp-commit stamp))))
    (cond
      ((null stamp) (%doctor-verdict :warn "docs/build.json missing - build first"))
      ((and commit (string= commit head))
       (%doctor-verdict :ok (format nil "docs/build.json matches HEAD ~A" head)))
      (t (%doctor-verdict (if *doctor-strict* :fail :warn)
                         (format nil "docs/build.json ~A != HEAD ~A"
                                 (or commit "none") head))))))

(defparameter +doctor-pii-patterns+
  '("identity-docs/"
    ;; Basename-anchored: real ID files are NRIC_front.jpg / NRIC_back.jpg.
    ;; NOT a bare "nric" — published posts legitimately contain the word.
    "(?i)(^|/)nric[_-]"
    "(?i)passport[_-]?(photo|pic)"
    "w-?8-?ben")
  "Tracked-path patterns that must never reach git (doctor.bb check-no-pii-tracked).")

(defun %doctor-check-no-pii-tracked ()
  (multiple-value-bind (code out) (%doctor-sh "git" "-C" *root* "ls-files")
    (declare (ignore code))
    (let* ((files (remove #'blankp (split-lines out)))
           (bad (remove-if-not
                 (lambda (file)
                   (some (lambda (regex) (ppcre:scan regex file))
                         +doctor-pii-patterns+))
                 files)))
      (if bad
          (%doctor-verdict :fail
                           (format nil "tracked: ~A"
                                   (join (%doctor-take bad 5) ", ")))
          (%doctor-verdict :ok)))))

(defun %doctor-post-files ()
  "Every *.md directly under posts/, sorted for deterministic output."
  (sort (remove-if-not (lambda (path) (string-equal (pathname-type path) "md"))
                       (uiop:directory-files
                        (uiop:ensure-directory-pathname (repo-file *src-dir*))))
        #'string< :key #'namestring))

(defun %doctor-frontmatter-files ()
  ;; Generated indexes mirror post content, and session notes are build-excluded.
  (remove-if (lambda (path)
               (let ((name (file-namestring path)))
                 (or (search "INDEX.md" name)
                     (search "TOPICS.md" name)
                     (search "POSTS-RISK.md" name)
                     (search "STALE.md" name)
                     (search "for-gemini-session-" (namestring path)))))
             (%doctor-post-files)))

(defun %doctor-frontmatter-head (path)
  "Lines up to the first `---` separator, skipping blank and legacy leading `---`."
  (let ((head '())
        (in-head nil))
    (dolist (line (split-lines (read-text path)))
      (cond
        ((not in-head)
         (unless (or (blankp line) (string= "---" (trim line)))
           (setf in-head t)
           (push line head)))
        ((string= "---" (trim line)) (return))
        (t (push line head))))
    (join (nreverse head) (string #\Newline))))

(defun %doctor-check-posts-frontmatter ()
  (let* ((files (%doctor-frontmatter-files))
         (bad (remove-if-not
               (lambda (path)
                 (let ((head (%doctor-frontmatter-head path)))
                   (not (and (search "Title:" head)
                             (search "Date:" head)
                             (search "Tags:" head)))))
               files)))
    (if bad
        (%doctor-verdict (if *doctor-strict* :fail :warn)
                         (format nil "~D missing frontmatter" (length bad)))
        (%doctor-verdict :ok (format nil "~D posts" (length files))))))

(defun %doctor-check-public-gitignored ()
  (multiple-value-bind (code _out)
      (%doctor-sh "git" "-C" *root* "check-ignore" "-v" "docs/")
    (declare (ignore _out))
    (if (zerop code)
        (%doctor-verdict :ok)
        (%doctor-verdict (if *doctor-strict* :fail :warn)
                         "docs/ not ignored"))))

(defun %doctor-published-hidden-p (path)
  (not (null (ppcre:scan "(?im)^Published:\\s*false\\s*$" (read-text path)))))

(defun %doctor-check-canonical-envelopes ()
  ;; Audit run-1 U8: a leading `---` Jekyll envelope once defeated the build's
  ;; frontmatter scan and published hidden drafts. Canonical is fields-then-`---`;
  ;; flag any recurrence (excluding dotfiles and build-excluded session notes).
  (let* ((files (remove-if (lambda (path)
                             (let ((name (file-namestring path)))
                               (or (char= #\. (char name 0))
                                   (search "for-gemini-session-" (namestring path)))))
                           (%doctor-post-files)))
         (bad (remove-if-not
               (lambda (path)
                 (let ((first-line (find-if-not #'blankp
                                                (split-lines (read-text path)))))
                   (and first-line (string= "---" (trim first-line)))))
               files)))
    (if bad
        (%doctor-verdict (if *doctor-strict* :fail :warn)
                         (format nil "~D leading---- envelope(s): ~A"
                                 (length bad)
                                 (join (mapcar #'namestring (%doctor-take bad 3))
                                       ", ")))
        (%doctor-verdict :ok "canonical envelopes"))))

(defun %doctor-check-hidden-not-built ()
  ;; Audit run-1 U8: no docs/*.html may exist for a source that declares
  ;; Published:false. Skips when docs/ is absent (fresh checkout); the build's
  ;; own fail-closed assertion is the primary control, this is the tripwire.
  (let ((pub (uiop:ensure-directory-pathname (repo-file *out-dir*))))
    (if (not (uiop:directory-exists-p pub))
        (%doctor-verdict :ok "no docs/ to check")
        (let ((leaked '()))
          (dolist (path (%doctor-post-files))
            (when (%doctor-published-hidden-p path)
              (let* ((stem (replace-all
                            "^[0-9]{4}-[0-9]{2}-[0-9]{2}-"
                            (replace-all "\\.md$" (file-namestring path) "")
                            ""))
                     (html (merge-pathnames (concatenate 'string stem ".html") pub)))
                (when (and (file-exists-p html)
                           (not (search "This page moved to" (read-text html))))
                  (push (list html path) leaked)))))
          (setf leaked (nreverse leaked))
          (if leaked
              (%doctor-verdict :fail
                               (format nil "hidden draft(s) built: ~A"
                                       (join (mapcar (lambda (pair)
                                                       (namestring (second pair)))
                                                     (%doctor-take leaked 3))
                                             ", ")))
              (%doctor-verdict :ok "no hidden drafts in docs/"))))))

;;; ── Entry point ──────────────────────────────────────────────────────────

(defun gate-doctor (&optional strict quiet)
  "Single-command repo health gate. Returns 0 when healthy, 1 on any failure;
under STRICT a warning also fails. QUIET suppresses ok/info lines (bb doctor --quiet)."
  (let ((*doctor-strict* (and strict t))
        (*doctor-quiet* (and quiet t))
        (*doctor-failures* 0)
        (*doctor-warnings* 0))
    (%doctor-check "git working tree clean" #'%doctor-check-git-clean)
    (%doctor-check "live site built from this repo (publish provenance)"
                   #'%doctor-check-live-provenance)
    (%doctor-check "no PII paths committed" #'%doctor-check-no-pii-tracked)
    (%doctor-check "posts/*.md frontmatter completeness"
                   #'%doctor-check-posts-frontmatter)
    (%doctor-check "canonical frontmatter envelopes (audit U8)"
                   #'%doctor-check-canonical-envelopes)
    (%doctor-check "hidden drafts absent from docs/ (audit U8)"
                   #'%doctor-check-hidden-not-built)
    (%doctor-check "docs/ is gitignored" #'%doctor-check-public-gitignored)
    (format t "~%")
    (format t "doctor: failures=~D warnings=~D~%"
            *doctor-failures* *doctor-warnings*)
    (cond
      ((plusp *doctor-failures*) 1)
      ((and *doctor-strict* (plusp *doctor-warnings*)) 1)
      (t 0))))
