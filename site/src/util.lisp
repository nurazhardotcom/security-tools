;;;; util.lisp — strings, files, subprocesses. No I/O policy lives here.
(in-package #:nurazhar.site)

;;; ── Paths ─────────────────────────────────────────────────────────────

(defvar *root* (uiop:getcwd)
  "Repository root. The CLI rebinds this before any build or gate runs.")

(defun repo-file (relative)
  "Return the absolute pathname of RELATIVE under *ROOT*."
  (merge-pathnames relative (uiop:ensure-directory-pathname *root*)))

;;; ── Text ──────────────────────────────────────────────────────────────

(defparameter +space-chars+ '(#\Space #\Tab #\Newline #\Return #\Page))

(defun trim (s)
  "Clojure-compatible trim: strip whitespace at both ends of S."
  (string-trim +space-chars+ (or s "")))

(defun blankp (s)
  (or (null s) (zerop (length (trim s)))))

(defun split-lines (s)
  "Split S on newlines like Clojure's str/split-lines: no trailing empty field."
  (let ((lines '())
        (start 0)
        (n (length s)))
    (loop for i from 0 below n
          when (char= (char s i) #\Newline)
            do (let ((end (if (and (> i start) (char= (char s (1- i)) #\Return))
                              (1- i) i)))
                 (push (subseq s start end) lines)
                 (setf start (1+ i))))
    (when (< start n)
      (push (subseq s start) lines))
    (nreverse lines)))

(defun join (strings &optional (separator ""))
  (with-output-to-string (out)
    (loop for (s . rest) on strings
          do (write-string s out)
          when rest do (write-string separator out))))

(defun replace-all (pattern text replacement)
  (ppcre:regex-replace-all pattern text replacement))

(defun slugify (s)
  "Lowercase, non-alphanumerics to dashes, no leading/trailing dash."
  (let ((slug (replace-all "[^a-z0-9]+" (string-downcase (or s "")) "-")))
    (string-trim '(#\-) slug)))

;;; ── Files ─────────────────────────────────────────────────────────────

(defun read-text (path)
  (uiop:read-file-string path :external-format :utf-8))

(defun write-text (path text)
  "Write TEXT as UTF-8 with no BOM and no added newline (Clojure spit parity)."
  (ensure-directories-exist path)
  (with-open-file (s path :direction :output :if-exists :supersede
                          :if-does-not-exist :create :external-format :utf-8)
    (write-string text s))
  path)

(defun file-exists-p (path)
  (and (probe-file path) t))

(defun delete-file-if-exists (path)
  (when (probe-file path) (delete-file path)))

(defun walk-files (directory &key (test (constantly t)))
  "Every regular file under DIRECTORY, depth-first."
  (let ((out '()))
    (labels ((walk (dir)
               (dolist (entry (uiop:directory-files dir))
                 (when (funcall test entry) (push entry out)))
               (dolist (sub (uiop:subdirectories dir))
                 (walk sub))))
      (when (uiop:directory-exists-p directory)
        (walk (uiop:ensure-directory-pathname directory))))
    (nreverse out)))

;;; ── Subprocesses ──────────────────────────────────────────────────────

(defun run (program args &key (input ""))
  "Run PROGRAM with ARGS, feeding INPUT on stdin.
Returns (values exit-code stdout stderr). Never signals on a non-zero exit."
  (uiop:run-program (cons program args)
                    :input (make-string-input-stream (or input ""))
                    :output :string
                    :error-output :string
                    :ignore-error-status t))

(defun sh-out (program &rest args)
  "Run PROGRAM for its stdout, trimmed. Signals if it exits non-zero."
  (multiple-value-bind (out err code) (run program args)
    (unless (zerop code)
      (error "~A ~{~A~^ ~} exited ~D: ~A" program args code (trim err)))
    (trim out)))

;;; ── JSON ──────────────────────────────────────────────────────────────

(defun json-parse (text)
  (yason:parse text))

;;; ── Site configuration ────────────────────────────────────────────────

(defparameter *src-dir* "site/posts")
(defparameter +blog-pagesize+ 25
  "Posts per blog page. Twenty-five keeps an index page near 10 KB gzip while
   staying long enough that the year groups still read as a year.")

(defparameter *out-dir* "docs")
(defparameter *css-dir* "site/assets")
(defparameter *base-url* "https://nurazhar.com")
(defun %assets-fingerprint ()
  "Cache-buster derived from the stylesheet the URLs point at, not from the
   clock: a rebuild with unchanged assets writes byte-identical HTML, so
   docs/ stays clean and a diff shows only what actually changed."
  (handler-case
    (let ((css (probe-file (pathname (cat *css-dir* "/styles.css")))))
      (if css
          (subseq (sha256-hex (uiop:read-file-string css)) 0 10)
          "dev"))
    (error () "dev")))

(defvar *build-id* nil
  "Cache-buster stamped into every stylesheet URL. NIL asks the assets.")

(defun build-id ()
  (or *build-id* (setf *build-id* (%assets-fingerprint))))

(defun iso-timestamp ()
  "UTC ISO-8601 stamp from SBCL itself, so no `date` process is spawned."
  (multiple-value-bind (sec min hour day month year)
      (decode-universal-time (get-universal-time) 0)
    (format nil "~4,'0D-~2,'0D-~2,'0DT~2,'0D:~2,'0D:~2,'0D.000Z"
            year month day hour min sec)))

(defun head-commit-timestamp ()
  "The HEAD commit's own UTC time, so a rebuild on one commit writes one
   identical stamp and docs/ stays clean. Falls back to now without git."
  (handler-case
      (let ((secs (parse-integer (trim (sh-out "git" "log" "-1" "--format=%ct")))))
        ;; git counts seconds from 1970-01-01, universal time from 1900-01-01.
        (multiple-value-bind (sec min hour day month year)
            (decode-universal-time (+ secs (+ 2208988800)) 0)
          (format nil "~4,'0D-~2,'0D-~2,'0DT~2,'0D:~2,'0D:~2,'0D.000Z"
                  year month day hour min sec)))
    (error () (iso-timestamp))))

;;; ── Hashing ───────────────────────────────────────────────────────────

(defun sha256-hex (text)
  "Lowercase hex SHA-256 of TEXT, via coreutils so no Lisp dependency is added."
  (multiple-value-bind (out err code)
      (run "sha256sum" nil :input text)
    (unless (zerop code)
      (error "sha256sum failed: ~A" (trim err)))
    (subseq (trim out) 0 64)))
