;;;; validate-post.lisp — per-post content validation.
;;;; Port of scripts/validate-post.bb: same checks in the same order, same
;;;; messages, same exit codes. One entry point: GATE-VALIDATE-POST.
(in-package #:nurazhar.site)

;;; ── Shared helpers ─────────────────────────────────────────────────────

(defparameter +vp-skip-files+ '("AGENTS" "CHANGELOG" "README" "for-gemini-session-ses_00b1")
  "Source stems that are documentation, not blog posts.")

(defun %vp-starts-with-p (prefix string)
  (and (>= (length string) (length prefix))
       (string= prefix string :end2 (length prefix))))

(defun %vp-regular-file-p (path)
  (let ((true-name (probe-file path)))
    (and true-name (null (uiop:directory-pathname-p true-name)))))

(defun %vp-stem (path)
  "Source stem of PATH: file name with the .md suffix removed."
  (replace-all "\\.md\\z" (file-namestring (pathname path)) ""))

(defun %vp-public-slug (stem)
  (replace-all "^[0-9]{4}-[0-9]{2}-[0-9]{2}-" stem ""))

(defun %vp-resolve (arg)
  "Resolve ARG (a .md file name or a public slug) to its relative source path.
Returns (values path stem), or (values nil nil) when no such file exists."
  (let ((candidate (format nil "~A/~A" *src-dir* arg))
        (with-md (format nil "~A/~A.md" *src-dir* arg)))
    (cond ((%vp-regular-file-p (repo-file candidate))
           (values candidate (%vp-stem candidate)))
          ((%vp-regular-file-p (repo-file with-md))
           (values with-md (%vp-stem with-md)))
          (t (values nil nil)))))

(defun %vp-strip-fenced-blocks (text)
  "TEXT without its ``` fenced blocks. Fence lines themselves are dropped."
  (let ((inside nil)
        (kept '()))
    (dolist (line (split-lines text))
      (if (%vp-starts-with-p "```" (trim line))
          (setf inside (not inside))
          (unless inside (push line kept))))
    (join (nreverse kept) (string #\Newline))))

(defun %vp-split-first (separator text)
  "Clojure (str/split text #\"---\" 2): split at the first occurrence only."
  (let ((pos (ppcre:scan separator text)))
    (if pos
        (values (subseq text 0 pos) (subseq text (+ pos (length separator))))
        (values text nil))))

;;; ── Check 1: frontmatter ──────────────────────────────────────────────

(defun %vp-frontmatter-errors (content)
  (let* ((lines (split-lines content))
         (head (subseq lines 0 (min 10 (length lines))))
         (has-title (some (lambda (l) (%vp-starts-with-p "Title: " l)) lines))
         (has-date (some (lambda (l) (%vp-starts-with-p "Date: " l)) lines))
         (has-tags (some (lambda (l) (%vp-starts-with-p "Tags: " l)) lines))
         (has-desc (some (lambda (l) (%vp-starts-with-p "Description: " l)) lines))
         (has-separator (some (lambda (l) (string= "---" (trim l))) head))
         (errors '()))
    (unless has-title (push "Missing 'Title:' in frontmatter" errors))
    (unless has-date (push "Missing 'Date:' in frontmatter" errors))
    (unless has-tags (push "Missing 'Tags:' in frontmatter" errors))
    (unless has-desc (push "Missing 'Description:' in frontmatter" errors))
    (unless has-separator (push "Missing '---' separator after frontmatter" errors))
    (nreverse errors)))

;;; ── Check 2: H1 is conversational, not quoted ─────────────────────────

(defun %vp-h1-errors (content)
  (when (ppcre:scan "^# \"(.+)\"" content)
    (list "H1 is wrapped in quotes — use conversational title without quotes")))

;;; ── Check 2b: canonical envelope ──────────────────────────────────────

(defun %vp-canonical-envelope-errors (content)
  (let ((first-line (first (member-if-not (lambda (l) (blankp l)) (split-lines content)))))
    (when (string= "---" (trim (or first-line "")))
      (list (concatenate 'string
                         "Leading '---' Jekyll envelope — use canonical fields-then-'---' format "
                         "(Title:/Date:/Tags:/Description: first, '---' separator, then body)")))))

;;; ── Check 3a: stray D2 leftovers ──────────────────────────────────────

(defun %vp-live-d2-p (content)
  "A top-level ```d2 opener (not nested inside another fenced example)."
  (let ((inside nil)
        (found nil))
    (dolist (line (split-lines content) found)
      (let ((line (trim line)))
        (cond ((and (not inside) (%vp-starts-with-p "```d2" line))
               (setf inside t found t))
              ((%vp-starts-with-p "```" line)
               (setf inside (not inside))))))))

(defun %vp-d2-errors (content)
  (let ((errors '())
        (prose (%vp-strip-fenced-blocks content)))
    (when (%vp-live-d2-p content)
      (push "```d2 fence found — D2 is retired; convert to an ```archify block, HTML cards, or a table"
            errors))
    (when (ppcre:scan "(?i)\\bdirection\\s*:" prose)
      (push "Stray 'direction:' layout directive in prose — leftover D2 fragment, delete it"
            errors))
    (when (ppcre:scan "(?i)\\bd2\\b" (replace-all "`[^`]*`" prose ""))
      (push "Inline mention of 'd2' in prose — D2 is retired; reword or wrap in backticks"
            errors))
    (nreverse errors)))

;;; ── Check 3f: archify IR references resolve ───────────────────────────

(defun %vp-archify-errors (content)
  (let ((errors '()))
    (ppcre:do-register-groups (ref) ("```archify\\s*\\n([\\s\\S]*?)\\n```" content)
      (let ((rel (trim ref)))
        (cond ((or (search ".." rel) (%vp-starts-with-p "/" rel))
               (push (format nil "archify ref '~A' escapes posts/ — use <slug>.archify/<name>.<type>.json"
                             rel)
                     errors))
              ((not (ppcre:scan "\\.(architecture|workflow|sequence|dataflow|lifecycle)\\.json\\z" rel))
               (push (concatenate 'string
                                  (format nil "archify ref '~A' needs a type suffix: " rel)
                                  ".architecture|.workflow|.sequence|.dataflow|.lifecycle.json")
                     errors))
              ((not (%vp-regular-file-p (repo-file (format nil "~A/~A" *src-dir* rel))))
               (push (format nil "archify IR not found: posts/~A" rel) errors)))))
    (nreverse errors)))

;;; ── Check 3g: ve specs carry no topology ──────────────────────────────

(defun %vp-json-has-flow-p (path)
  "True when PATH parses as a spec whose sections carry a `flow` key.
A malformed spec is the renderer's problem, so parse errors mean no verdict."
  (let ((parsed (handler-case (json-parse (read-text path)) (error () nil))))
    (and (hash-table-p parsed)
         (some (lambda (section)
                 (and (hash-table-p section)
                      (nth-value 1 (gethash "flow" section))))
               (gethash "sections" parsed)))))

(defun %vp-ve-errors (content)
  (let ((errors '()))
    (ppcre:do-register-groups (ref) ("```ve\\s*\\n([\\s\\S]*?)\\n```" content)
      (let ((rel (trim ref)))
        (cond ((or (search ".." rel) (%vp-starts-with-p "/" rel))
               (push (format nil "ve spec '~A' escapes posts/ — use <slug>.ve/<name>.json" rel)
                     errors))
              ((not (ppcre:scan "\\.json\\z" rel))
               (push (format nil "ve spec '~A' must be a .json file" rel) errors))
              (t
               (let ((file (repo-file (format nil "~A/~A" *src-dir* rel))))
                 (cond ((not (%vp-regular-file-p file))
                        (push (format nil "ve spec not found: posts/~A" rel) errors))
                       ((%vp-json-has-flow-p file)
                        (push (concatenate 'string
                                           (format nil "ve spec '~A' has a `flow` section — topology belongs to " rel)
                                           "archify; convert to an ```archify block or drop the flow")
                              errors))))))))
    (nreverse errors)))

;;; ── Check 4: visual content ───────────────────────────────────────────

(defun %vp-diagram-errors (content)
  (unless (or (ppcre:scan "```archify" content)
              (ppcre:scan "<!-- diagram:cards" content)
              (ppcre:scan "\\|.*\\|.*\\|" content))
    (list "Post has no diagrams or tables — add visual content")))

;;; ── Check 5: personal hook opening ────────────────────────────────────

(defun %vp-command-like-opening-p (line)
  "Clojure (re-matches #\"(?i)`[a-z]|^\\$ |^\\s*[a-z-]+:\\s\" LINE): whole-string match."
  (ppcre:scan "(?i)\\A(?:`[a-z]|\\$ |\\s*[a-z-]+:\\s)\\z" line))

(defun %vp-hook-errors (content)
  (multiple-value-bind (before after) (%vp-split-first "---" content)
    (declare (ignore before))
    (let* ((after (or after ""))
           (lines (split-lines after))
           (opening (first (member-if-not (lambda (l)
                                            (or (blankp l)
                                                (%vp-starts-with-p "##" (trim l))))
                                          lines))))
      (cond ((blankp after)
             (list "Post has no body content after frontmatter"))
            ((null opening)
             (list "Opening hook required — post must contain a personal-story paragraph"))
            ((%vp-starts-with-p "# " opening)
             (list (concatenate 'string
                                "Opening line is a body H1 — it duplicates the rendered title. "
                                "Use a level-2 section heading or personal hook instead.")))
            ((%vp-command-like-opening-p opening)
             (list "Opening line looks like a command/code block — use a personal hook"))
            (t nil)))))

;;; ── Check 6a: frontmatter Date shape ──────────────────────────────────

(defun %vp-days-in-month (year month)
  (let ((leap (and (zerop (mod year 4))
                   (or (not (zerop (mod year 100)))
                       (zerop (mod year 400))))))
    (case month
      ((1 3 5 7 8 10 12) 31)
      ((4 6 9 11) 30)
      (2 (if leap 29 28))
      (t 0))))

(defun %vp-valid-date-p (value)
  "VALUE already matches YYYY-MM-DD; check it is a real calendar date."
  (let ((year (parse-integer value :start 0 :end 4))
        (month (parse-integer value :start 5 :end 7))
        (day (parse-integer value :start 8 :end 10)))
    (and (<= 1 month 12)
         (<= 1 day (%vp-days-in-month year month)))))

(defun %vp-date-errors (content)
  (let* ((line (find-if (lambda (l) (%vp-starts-with-p "Date: " l)) (split-lines content)))
         (value (when line (trim (replace-all "^Date:\\s*" line "")))))
    (cond ((or (null value) (zerop (length value))) nil)
          ((not (ppcre:scan "\\A[0-9]{4}-[0-9]{2}-[0-9]{2}\\z" value))
           (list (format nil "Date '~A' is not YYYY-MM-DD format" value)))
          ((not (%vp-valid-date-p value))
           (list (format nil "Date '~A' is not a valid calendar date" value)))
          (t nil))))

;;; ── Check 6: short paragraphs ─────────────────────────────────────────

(defun %vp-paragraph-errors (content)
  (let* ((no-code (ppcre:regex-replace-all "```[\\s\\S]*?```" content ""))
         (no-tables (ppcre:regex-replace-all "(?m)(?:^\\|.*\\|\\s*\\n?)+" no-code ""))
         (long (count-if (lambda (paragraph) (> (length (split-lines paragraph)) 8))
                         (ppcre:split "\\n\\n" no-tables))))
    (when (plusp long)
      (list (format nil "Found ~D paragraphs with >8 lines — keep paragraphs shorter" long)))))

;;; ── Check 7: bold key terms ───────────────────────────────────────────

(defun %vp-bold-errors (content)
  (let ((bold-count (length (ppcre:all-matches-as-strings "\\*\\*[^*]+\\*\\*" content))))
    (when (< bold-count 3)
      (list (format nil "Only ~D bold terms found — add more bold key terms for scanability"
                    bold-count)))))

;;; ── Check 8: extensionless in-body links ──────────────────────────────

(defun %vp-link-errors (content)
  (let ((prose (replace-all "`[^`]*`" (%vp-strip-fenced-blocks content) ""))
        (errors '()))
    (ppcre:do-matches-as-strings (full "\\]\\(([^)\\s]+)\\)" prose)
      (let ((target (subseq full 2 (1- (length full)))))
        (let ((lower (string-downcase target)))
          (when (and (not (ppcre:scan "://" lower))
                     (not (%vp-starts-with-p "mailto:" lower))
                     (not (%vp-starts-with-p "#" lower))
                     (ppcre:scan "\\.(html|md)([?#]|\\z)" lower))
            (push (format nil "In-body link '~A' uses .html/.md — link extensionless ([x](other-post))"
                          full)
                  errors)))))
    (nreverse errors)))

;;; ── Gate ──────────────────────────────────────────────────────────────

(defun gate-validate-post (slug)
  "Validate one post against the AGENTS.md post constraints.
SLUG is a .md file name or a public slug; NIL prints the usage line.
Prints the same lines as scripts/validate-post.bb and returns its exit code."
  (when (null slug)
    (format t "Usage: bb scripts/validate-post.bb <post-file-or-slug>~%")
    (return-from gate-validate-post 1))
  (multiple-value-bind (path stem) (%vp-resolve slug)
    (cond ((null path)
           (format t "❌ File not found: ~A (expected a .md filename or public slug)~%" slug)
           1)
          ((member stem +vp-skip-files+ :test #'string=)
           (format t "⏭️  ~A — skipped (not a blog post)~%" stem)
           0)
          (t
           (let* ((content (read-text (repo-file path)))
                  (public-slug (%vp-public-slug stem))
                  (errors (append (%vp-frontmatter-errors content)
                                  (%vp-canonical-envelope-errors content)
                                  (%vp-h1-errors content)
                                  (%vp-hook-errors content)
                                  (%vp-date-errors content)
                                  (%vp-d2-errors content)
                                  (%vp-archify-errors content)
                                  (%vp-ve-errors content)
                                  (%vp-diagram-errors content)
                                  (%vp-paragraph-errors content)
                                  (%vp-bold-errors content)
                                  (%vp-link-errors content))))
             (cond ((null errors)
                    (format t "✅ ~A passed all validation checks (public slug: ~A)~%"
                            path public-slug)
                    0)
                   (t
                    (format t "❌ ~A failed validation:~%" path)
                    (dolist (error errors)
                      (format t "   • ~A~%" error))
                    1)))))))
