;;;; dates.lisp — date-surface and content-risk gates.
;;;; Ports of tests/no-public-dates.bb (corpus form: the built docs/ tree is
;;;; the renderer) and bin/guard-content.bb. One entry point per gate:
;;;; GATE-NO-PUBLIC-DATES and GATE-GUARD-CONTENT.
(in-package #:nurazhar.site)

;;; ── Surface helpers ────────────────────────────────────────────────────

(defun %dates-regular-file-p (path)
  (let ((true-name (probe-file path)))
    (and true-name (null (uiop:directory-pathname-p true-name)))))

(defun %dates-public-path (relative)
  (repo-file (format nil "~A/~A" *out-dir* relative)))

(defun %dates-surface (relative)
  "Built docs/ file RELATIVE as text, or NIL when the build did not emit it."
  (let ((path (%dates-public-path relative)))
    (when (%dates-regular-file-p path)
      (read-text path))))

(defun %dates-files-matching (pattern)
  (remove-if-not (lambda (path) (ppcre:scan pattern (file-namestring path)))
                 (uiop:directory-files (repo-file (format nil "~A/" *out-dir*)))))

(defun %dates-markdown-files ()
  "Every published post source. An unpublished source has no post page."
  (remove-if-not
   (lambda (path)
     (and (ppcre:scan "\\.md\\z" (file-namestring path))
          (not (member (file-namestring path)
               '("INDEX.md" "TOPICS.md" "POSTS-RISK.md" "README.md"
                 "CHANGELOG.md" "AGENTS.md" "PAUSE-POINT.md" "STALE.md")
               :test #'string=))
          (not (ppcre:scan "(?im)^Published:\\s*false\\s*$" (read-text path)))))
   (uiop:directory-files (repo-file (format nil "~A/" *src-dir*)))))

(defun %dates-public-slug (source-path)
  (replace-all "^[0-9]{4}-[0-9]{2}-[0-9]{2}-"
               (replace-all "\\.md\\z" (file-namestring source-path) "")
               ""))

;;; ── What counts as a rendered date ─────────────────────────────────────

(defun %dates-date-line-p (text)
  "True when TEXT has a line that renders a frontmatter date.
A bare date in prose is not a rendering; a labelled or standalone date line is."
  (some (lambda (line)
          (let ((line (trim line)))
            (or (ppcre:scan "^\\*\\*Date:\\*\\*" line)
                (ppcre:scan "^Date:\\s*[0-9]{4}-[0-9]{2}-[0-9]{2}" line)
                (ppcre:scan "^[-*+]\\s*Date:\\s*[0-9]{4}-[0-9]{2}-[0-9]{2}" line)
                (ppcre:scan "^\\*?[0-9]{4}-[0-9]{2}-[0-9]{2}\\*?$" line))))
        (split-lines text)))

(defun %dates-html-date-markup-p (text)
  "True when an HTML surface carries a rendered date element.
Post bodies legitimately quote frontmatter examples (`Date: ...` lines), so only
date-bearing markup counts here; text surfaces use %DATES-DATE-LINE-P."
  (or (ppcre:scan "<time" text)
      (ppcre:scan "class=\"post-date\"" text)
      (ppcre:scan "datetime=\"[0-9]{4}-[0-9]{2}-[0-9]{2}\"" text)))

;;; ── Gate 1: no public dates ────────────────────────────────────────────

(defun gate-no-public-dates ()
  "Fail on any rendered date on any public surface.
Scans the built site: post pages, archive, tag pages, index, feed.xml,
sitemap.xml, llms.txt and llms-full.txt. A missing surface fails closed.
Returns 0 when clean, 1 when any surface renders a date."
  (let ((failures 0))
    (labels ((check! (label okp)
               (if okp
                   (format t "  ok   ~A~%" label)
                   (progn (format t "  FAIL ~A~%" label)
                          (incf failures))))
             (no-markup-p (text)
               (and text (not (%dates-html-date-markup-p text))))
             (no-date-line-p (text)
               (and text (not (%dates-date-line-p text)))))
      ;; HTML surfaces.
      (format t "== no-public-dates: html surfaces ==~%")
      (let* ((pages (loop for source in (%dates-markdown-files)
                          for text = (%dates-surface (format nil "~A.html"
                                                             (%dates-public-slug source)))
                          when text collect (cons source text)))
             (tag-pages (loop for file in (%dates-files-matching "^tag-.*\\.html\\z")
                              for text = (%dates-surface (file-namestring file))
                              when text collect text))
             (archive (%dates-surface "archive.html"))
             (index (%dates-surface "index.html")))
        (check! "post pages exist" (plusp (length pages)))
        (check! "post page has no <time> element"
                (every (lambda (page) (not (ppcre:scan "<time" (cdr page)))) pages))
        (check! "post page has no post-date class"
                (every (lambda (page) (not (ppcre:scan "class=\"post-date\"" (cdr page)))) pages))
        (check! "post page hides post dates"
                (every (lambda (page) (no-markup-p (cdr page))) pages))
        (check! "post page still shows title"
                (every (lambda (page) (ppcre:scan "class=\"post-title\"" (cdr page))) pages))
        (check! "archive has no <time> element"
                (and archive (not (ppcre:scan "<time" archive))))
        (check! "archive hides post dates" (no-markup-p archive))
        (check! "tag pages exist" (plusp (length tag-pages)))
        (check! "tag page has no <time> element"
                (every (lambda (text) (not (ppcre:scan "<time" text))) tag-pages))
        (check! "tag page hides post dates"
                (every #'no-markup-p tag-pages))
        (check! "index has no <time> element"
                (and index (not (ppcre:scan "<time" index))))
        (check! "index hides post dates" (no-markup-p index)))
      ;; XML and plain-text emitters.
      (format t "== no-public-dates: feed/sitemap/llms emitters ==~%")
      (let ((feed (%dates-surface "feed.xml"))
            (sitemap (%dates-surface "sitemap.xml"))
            (llms (%dates-surface "llms.txt"))
            (llms-full (%dates-surface "llms-full.txt")))
        (check! "feed has no pubDate"
                (and feed (not (ppcre:scan "pubDate" feed))))
        (check! "feed hides post dates" (no-date-line-p feed))
        (check! "sitemap has no lastmod"
                (and sitemap (not (ppcre:scan "lastmod" sitemap))))
        (check! "sitemap hides post dates" (no-date-line-p sitemap))
        (check! "llms.txt has no Date line" (no-date-line-p llms))
        (check! "llms.txt hides post dates" (no-date-line-p llms))
        (check! "llms-full has no Date line" (no-date-line-p llms-full))
        (check! "llms-full hides post dates" (no-date-line-p llms-full)))
      ;; Private records keep their dates.
      (format t "== no-public-dates: private record intact ==~%")
      (let ((index-file (repo-file (format nil "~A/INDEX.md" *src-dir*))))
        (check! "posts/INDEX.md still tracks dates (private)"
                (and (%dates-regular-file-p index-file)
                     (ppcre:scan "[0-9]{4}-[0-9]{2}-[0-9]{2}" (read-text index-file)))))
      (check! "frontmatter Date: still required by validator"
              (let ((gate (repo-file "site/gates/validate-post.lisp"))
                    (script (repo-file "site/gates/validate-post.lisp")))
                (cond ((%dates-regular-file-p gate)
                       (ppcre:scan "Missing 'Date:'" (read-text gate)))
                      ((%dates-regular-file-p script)
                       (ppcre:scan "Missing 'Date:'" (read-text script)))
                      (t nil))))
      (cond ((plusp failures)
             (format t "~%❌ no-public-dates FAILED: ~D check(s)~%" failures)
             1)
            (t
             (format t "~%✅ no-public-dates: all checks pass.~%")
             0)))))

;;; ── Gate 2: content risk (fail closed) ─────────────────────────────────

(defparameter +guard-terms+
  '("salary" "SGD \\d+" "Sudhakar" "DBS FAILED" "moonlight" "Tiananmen")
  "Risk terms in the reference gate's order. Each string is both the cl-ppcre
pattern and the text reported on a hit, matching Clojure's printed regex.")

(defun gate-guard-content (&optional (dir *src-dir*))
  "Fail closed on risk language in the markdown under DIR (default posts/).
Compensation and SGD figures, named individuals, employer-failure narratives,
side-work framing and political references. Stops at the first hit.
Returns 0 when clean, 1 on a violation."
  (let* ((directory (string-right-trim "/" dir))
         (files (sort (remove-if-not (lambda (path) (ppcre:scan "\\.md\\z" (file-namestring path)))
                                     (uiop:directory-files (repo-file (format nil "~A/" directory))))
                      #'string<
                      :key (lambda (path) (format nil "~A/~A" directory (file-namestring path))))))
    (format t "Scanning ~D posts for content risk...~%" (length files))
    (dolist (file files)
      (let ((relative (format nil "~A/~A" directory (file-namestring file)))
            (content (read-text file)))
        (dolist (term +guard-terms+)
          (when (ppcre:scan term content)
            (format t "[FAIL-CLOSED] Violation found in ~A: ~A~%" relative term)
            (return-from gate-guard-content 1)))))
    (format t "[PASS] All content gates clean.~%")
    0))
