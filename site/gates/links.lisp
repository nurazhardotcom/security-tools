;;;; links.lisp - internal link gate. Port of scripts/validate_links.clj.
;;;;
;;;; Walks the built site, extracts every href/src attribute, resolves it
;;;; against the output tree and fails on a target that does not exist.
;;;; Extensionless Pages URLs resolve through <path>.html and <path>/index.html.
;;;; External http(s) targets are skipped unless --check-external is passed.
(in-package #:nurazhar.site)

;;; -- URL predicates ------------------------------------------------------

(defun links-prefix-p (prefix string)
  (let ((n (length prefix)))
    (and (<= n (length string)) (string= prefix string :end2 n))))

(defun links-external-http-p (url)
  (or (links-prefix-p "http://" url)
      (links-prefix-p "https://" url)))

(defun links-external-p (url)
  "True for targets this gate never resolves: schemes and same-page fragments."
  (or (links-external-http-p url)
      (links-prefix-p "mailto:" url)
      (links-prefix-p "tel:" url)
      (links-prefix-p "data:" url)
      (links-prefix-p "#" url)))

(defun links-full-match-p (regex string)
  (multiple-value-bind (start end) (ppcre:scan regex string)
    (and start (zerop start) (= end (length string)))))

(defun links-http-safe-p (url)
  "Only probe URLs curl can interpret: http(s), no placeholder, and not a bare
origin (root-only preconnect hints legitimately answer 404)."
  (and (links-external-http-p url)
       (not (search "..." url :test #'char=))
       (not (links-full-match-p "https?://[^/]+/?" url))))

(defun links-strip-query-fragment (url)
  (let ((u (ppcre:regex-replace "\\?.*" url "")))
    (ppcre:regex-replace "#.*" u "")))

;;; -- Path handling -------------------------------------------------------

(defun links-html-dir (rel-html)
  "Leading path component of REL-HTML: \"posts/foo/index.html\" -> \"posts\",
and a bare \"index.html\" -> \"\"."
  (let ((i (position #\/ rel-html)))
    (if i (subseq rel-html 0 i) "")))

(defun links-normalize (path)
  "Collapse \".\", \"..\" and empty components the way java.nio Paths.normalize
does, so \"docs/a/../b\" becomes \"docs/b\"."
  (let ((absolute (and (plusp (length path)) (char= (char path 0) #\/)))
        (parts '()))
    (dolist (part (ppcre:split "/" path))
      (cond ((or (string= part "") (string= part ".")) nil)
            ((string= part "..")
             (if (and parts (not (string= (car parts) "..")))
                 (pop parts)
                 (push ".." parts)))
            (t (push part parts))))
    (let ((joined (join (nreverse parts) "/")))
      (if absolute (concatenate 'string "/" joined) joined))))

(defun links-resolve-relative (public-dir rel-html url)
  "Resolve URL, referenced from REL-HTML, to a path relative to PUBLIC-DIR.
Returns NIL when the reference is external, empty, or escapes the tree."
  (when (and (plusp (length url))
             (not (string= url "..."))
             (not (ppcre:scan "\\{\\{" url))
             (not (links-external-p url)))
    (let ((clean (links-strip-query-fragment url)))
      (when (plusp (length clean))
        (if (char= (char clean 0) #\/)
            (let ((rel (subseq clean 1)))
              (unless (search ".." rel)
                (if (blankp rel) "index.html" rel)))
            (let* ((from-dir (concatenate 'string public-dir "/"
                                          (links-html-dir rel-html)))
                   (candidate (concatenate 'string from-dir "/" clean))
                   (normalized (links-normalize candidate))
                   (root-prefix (concatenate 'string public-dir "/")))
              (cond ((links-prefix-p root-prefix normalized)
                     (subseq normalized (length root-prefix)))
                    ((and (plusp (length normalized))
                          (char= (char normalized 0) #\/))
                     (subseq normalized 1)))))))))

(defun links-resolve-target (existing target)
  "Match TARGET against the built files, trying the extensionless Pages
convention: \"foo\" -> \"foo.html\", \"foo/\" -> \"foo/index.html\".
Returns the existing path, or NIL."
  (loop for candidate in (remove-duplicates
                          (list target
                                (concatenate 'string target ".html")
                                (concatenate 'string target "/index.html"))
                          :test #'string=)
        when (gethash candidate existing)
          return candidate))

;;; -- External probes (opt-in) -------------------------------------------

(defun links-http-code (url)
  "curl -L status code for URL, or -1 on any network or parse failure."
  (handler-case
      (multiple-value-bind (stdout stderr code)
          (run "curl" (list "-Ls" "-o" "/dev/null" "-w" "%{http_code}"
                            "--max-time" "15" url))
        (declare (ignore stderr code))
        (or (ignore-errors (parse-integer (trim stdout) :junk-allowed t)) -1))
    (error () -1)))

(defun links-check-external-url (url)
  "Probe URL once, retrying a 4xx/5xx after a pause to tolerate transients."
  (let ((first-code (links-http-code url)))
    (if (and first-code (<= 400 first-code) (< first-code 600))
        (progn (sleep 3) (links-http-code url))
        first-code)))

;;; -- Attribute extraction -------------------------------------------------

(defun links-collect-refs (content regex)
  "Every attribute value matched by REGEX in CONTENT, in document order.
The match is the whole attribute (`href="x"`), so the value is what sits
between the two quote characters."
  (let ((refs '()))
    (dolist (match (ppcre:all-matches-as-strings regex content) (nreverse refs))
      (let ((pos (position #\= match)))
        (when pos
          (push (subseq match (+ pos 2) (1- (length match))) refs))))))

(defun links-existing-files (out-path files)
  "Hash set of every regular file under OUT-PATH, keyed by its relative path."
  (let ((existing (make-hash-table :test #'equal)))
    (dolist (file files)
        (setf (gethash (enough-namestring file (uiop:ensure-directory-pathname out-path))
                       existing)
              t))
    existing))

;;; -- Gate -----------------------------------------------------------------

(defun gate-validate-links (&optional argv)
  "Validate internal links in the built site. Returns the process exit code.
ARGV is the argument list the CLI forwards after the subcommand:
--check-external opts into network probes, and any non-flag argument names the
output directory (default: public)."
  (let* ((check-external
           (and (some (lambda (a)
                        (member a '("--check-external" "--check-external=true")
                                :test #'string=))
                      argv)
                t))
         (public-dir (or (find-if (lambda (a) (not (links-prefix-p "--" a))) argv)
                         *out-dir*))
         (out-path (repo-file public-dir)))
    (unless (uiop:directory-exists-p out-path)
      (format *error-output*
              "Error: ~a directory does not exist. Run 'bb build' first.~%"
              public-dir)
      (return-from gate-validate-links 1))
    (let* ((files (walk-files out-path))
           (existing (links-existing-files out-path files))
           (html-files '()))
      (dolist (file files)
          (let ((rel (enough-namestring file (uiop:ensure-directory-pathname out-path))))
          (when (ppcre:scan "\\.html$" rel)
            (push (cons rel file) html-files))))
      (setf html-files (sort html-files #'string< :key #'car))
      (let ((broken '())
            (externals (make-hash-table :test #'equal))
            (external-src (make-hash-table :test #'equal))
            (md-links '()))
        (dolist (entry html-files)
          (let ((rel-html (car entry))
                (content (read-text (cdr entry))))
            (dolist (url (links-collect-refs
                          content "(?:href|src)=[\"']([^\"']+)[\"']"))
              (cond
                ((links-http-safe-p url)
                 (setf (gethash url externals) t)
                 (setf (gethash url external-src) rel-html))
                ((links-external-p url) nil)
                ((ppcre:scan "\\.md$" url)
                 (push (cons rel-html url) md-links))
                (t
                 (let ((target (links-resolve-relative public-dir rel-html url)))
                   (when (and target (not (links-resolve-target existing target)))
                     (push (list rel-html url target) broken))))))))
        (setf broken (nreverse broken)
              md-links (nreverse md-links))
        (format t "Validated ~D HTML files.~%" (length html-files))
        (format t "MD Links count: ~D~%" (length md-links))
        (dolist (link md-links)
          (format t "  - In ~a: link to ~a~%" (car link) (cdr link)))
        (format t "Broken Links count: ~D~%" (length broken))
        (dolist (entry broken)
          (format t "  - In ~a: broken reference ~a (expected at ~a)~%"
                  (first entry) (second entry) (third entry)))
        (let ((blocked '())
              (warnings '()))
          (when check-external
            (terpri)
            (format t "🌐 Checking ~D unique external URLs (this takes a while)...~%"
                    (hash-table-count externals))
            (dolist (url (sort (loop for key being the hash-keys of externals
                                     collect key)
                               #'string<))
              (let ((code (links-check-external-url url))
                    (src (or (gethash url external-src) "")))
                (cond
                  ((<= 200 code 399)
                   (format t "  ✅ ~a (from ~a)~%" url src))
                  ((or (= code 404) (= code 410))
                   (format t "  ❌ ~a — ~a (from ~a)~%" url code src)
                   (push (list url code src) blocked))
                  ((= code -1)
                   (format t "  ⚠️  ~a — network/timeout (from ~a)~%" url src)
                   (push (list url "timeout" src) warnings))
                  (t
                   (format t "  ⚠️  ~a — HTTP ~a (bot-block or transient, from ~a)~%"
                           url code src)
                   (push (list url code src) warnings)))
                (sleep 0.25)))
            (format t "Broken External (404/410): ~d   ·   Warnings: ~d~%"
                    (length blocked) (length warnings)))
          (cond
            (broken
             (format t "❌ Broken internal links found above.~%")
             1)
            ((and check-external blocked)
             (format t "❌ Broken external links (404/410) found above — fix these.~%")
             1)
            (t
             (format t "✅ All checked links are working perfectly!~%")
               0))))))
)
