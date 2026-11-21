;;;; site-test.lisp — coherence of the published tree with the repository.
;;;;
;;;; These checks hold the GitHub Pages contract: the site is built by this
;;;; repository, ships no other runtime's artifacts, and every page is one
;;;; document with the same shell and the same social links.
(in-package :security-tools/test)

(defun site-root (name) (merge-pathnames name *project-root*))

(defun docs-file (name)
  (merge-pathnames (concatenate 'string "docs/" name) *project-root*))

(defun docs-files (pattern)
  (let ((dir (docs-file "")))
    (if (uiop:directory-exists-p dir)
        (remove-if-not (lambda (p) (ppcre:scan pattern (file-namestring p)))
                       (uiop:directory-files dir))
        '())))

(deftest site-build-entry-point
  (is (probe-file (site-root "bin/site")))
  (is (search "sbcl" (uiop:read-file-string (site-root "bin/site")))))

(deftest site-sources-present
  (dolist (f '("package.lisp" "matcher.lisp" "json.lisp" "util.lisp" "html.lisp"
               "markdown.lisp" "templates.lisp" "feeds.lisp" "build.lisp"))
    (is (probe-file (site-root (concatenate 'string "site/src/" f)))))
  (dolist (f '("validate-post" "links" "dates" "neutral" "ip-leak" "pdpa"
               "spellcheck" "aggregate" "doctor"))
    (is (probe-file (site-root (concatenate 'string "site/gates/" f ".lisp")))))
  (is (= 239 (length (directory (site-root "site/posts/*.md"))))))

(deftest site-has-no-third-party-lisp
  (dolist (f '("site/src/package.lisp" "site/src/matcher.lisp" "site/src/json.lisp"
               "site/src/util.lisp" "site/src/html.lisp" "site/src/markdown.lisp"
               "site/src/templates.lisp" "site/src/feeds.lisp" "site/src/build.lisp"))
    (let ((text (uiop:read-file-string (site-root f))))
      (is (not (search "ql:quickload" text)))
      (is (not (search "quickload" text))))))

(deftest site-pages-contract
  "When docs/ exists it must carry the GitHub Pages contract."
  (let ((index (docs-file "index.html")))
    (when (probe-file index)
      (is (probe-file (docs-file "CNAME")))
      (is (probe-file (docs-file ".nojekyll")))
      (is (probe-file (docs-file "build.json")))
      (is (string= "nurazhar.com"
                   (string-trim '(#\Space #\Newline #\Return #\Tab)
                                (uiop:read-file-string (docs-file "CNAME")))))
      (is (string= "nurazhar.com"
                   (string-trim '(#\Space #\Newline #\Return #\Tab)
                                (uiop:read-file-string (site-root "CNAME")))))
      (is (probe-file (site-root "site/assets/htmx.min.js")))
      (dolist (f '("feed.xml" "sitemap.xml" "robots.txt" "llms.txt"
                   "llms-full.txt" "404.html"))
        (is (probe-file (docs-file f))))
      (let ((html (uiop:read-file-string index)))
        (is (search "hx-boost=\"true\"" html))
        (is (search "htmx.min.js" html))
        (is (search "https://www.linkedin.com/in/nur-azhar" html))
        (is (search "https://github.com/nurazhardotcom" html))
        (is (not (search "cloudflareinsights" html)))
        (is (not (search "data-cf-beacon" html))))
      (is (>= (length (docs-files "^tag-.*\\.html\\z")) 430))
      (let ((published 0))
        (dolist (src (directory (site-root "site/posts/*.md")))
          (let ((text (uiop:read-file-string src)))
            (unless (or (ppcre:scan "(?im)^Published:\\s*false\\s*$" text)
                        (member (file-namestring src)
                                '("INDEX.md" "TOPICS.md" "POSTS-RISK.md" "README.md")
                                :test #'string=))
              (let* ((slug (ppcre:regex-replace-all
                             "^[0-9]{4}-[0-9]{2}-[0-9]{2}-"
                             (pathname-name src) ""))
                     (page (docs-file (concatenate 'string slug ".html"))))
                (incf published)
                (is (probe-file page))
                (is (search "class=\"post-title\""
                            (uiop:read-file-string page)))))))
        (is (= 177 published))))))

(deftest site-has-no-cloudflare-artifacts
  (dolist (name '("wrangler.jsonc" "_headers" "_redirects" "public"))
    (is (null (probe-file (site-root name)))))
  (let ((pages (docs-files "\\.html\\z")))
    (is (every (lambda (p) (not (search "cloudflareinsights"
                                        (uiop:read-file-string p))))
               pages))))
