;;;; build.lisp — discover -> render -> spit. The entry point `site build` runs.
(in-package #:nurazhar.site)

(defparameter +non-post-html+ '("index" "blog" "agentic-ai-security" "hire"))

(defparameter +excluded-markdown+
  '("CHANGELOG.md" "AGENTS.md" "README.md" "PAUSE-POINT.md" "INDEX.md"
    "TOPICS.md" "STALE.md" "POSTS-RISK.md"
    "for-gemini-session-ses_00b1.md" "limit-session-ses_00b1.md"))

(defparameter +max-build-workers+ 4)

(defvar *print-lock* (sb-thread:make-mutex :name "stdout"))

(defmacro with-print-lock (&body body)
  `(sb-thread:with-mutex (*print-lock*) ,@body))

;;; ─── Blog pagination ───────────────────────────────────────────────────

(defun %blog-chunks (posts)
  "POSTS sliced into page-sized lists, newest page first."
  (let ((out '()) (rest posts))
    (loop while rest
          do (push (subseq rest 0 (min +blog-pagesize+ (length rest))) out)
             (setf rest (nthcdr +blog-pagesize+ rest)))
    (nreverse out)))

(defun %blog-page-stub (page total)
  "Serve /blog/PAGE/ as well as /blog/PAGE, the way posts serve /slug/."
  (let ((idx (repo-file (cat "docs/blog/" page "/index.html"))))
    (ensure-directories-exist idx)
    (write-text idx
        (cat "<!DOCTYPE html><html lang=\"en\"><head><meta charset=\"utf-8\" />"
             "<title>Blog, page " page " of " total "</title>"
             "<link rel=\"canonical\" href=\"" *base-url* "/blog/" page "\" />"
             "<meta http-equiv=\"refresh\" content=\"0; url=" *base-url* "/blog/" page "\" />"
             "</head><body><p><a href=\"/blog/" page "\">Blog, page " page " of " total
             "</a></p></body></html>"))))

(defun generate-blog-pages (posts)
  "Write /blog plus /blog/N for however many pages POSTS need."
  (let* ((chunks (%blog-chunks posts))
         (pages (length chunks))
         (total (length posts)))
    (write-text (repo-file "docs/blog.html")
                (render-blog-html (first chunks) :page 1 :pages pages :total total))
    (loop for chunk in (rest chunks)
          for page from 2
          do (let ((out (repo-file (cat "docs/blog/" page ".html"))))
               (ensure-directories-exist out)
               (write-text out (render-blog-html chunk :page page :pages pages :total total))
               (%blog-page-stub page pages)))
    (format t "   📚 Blog: ~D posts over ~D page(s)~%" total pages)))


;;; ─── Search index ───────────────────────────────────────────────────────

(defun %json-string (s)
  "S as a JSON string literal, escaping only what JSON requires."
  (let ((out (make-string-output-stream)))
    (write-string "\"" out)
    (loop for ch across s
          do (case ch
               (#\" (write-string "\\\"" out))
               (#\\ (write-string "\\\\" out))
               (#\Newline (write-string "\\n" out))
               (#\Return (write-string "\\r" out))
               (#\Tab (write-string "\\t" out))
               (t (write-char ch out))))
    (write-string "\"" out)
    (get-output-stream-string out)))

(defun write-search-index (posts)
  "Emit docs/search-index.json: the fields the in-page search filters on.
   Serving the index statically keeps search a client concern, with no API."
  (let ((rows (mapcar (lambda (post)
                         (cat "{\"t\":" (%json-string (or (post-title post) (post-slug post)))
                              ",\"s\":" (%json-string (post-slug post))
                              ",\"d\":" (%json-string (or (post-description post) ""))
                              ",\"g\":" (%json-string (or (post-tags post) "")) "}"))
                       posts)))
    (write-text (repo-file "docs/search-index.json")
                (cat "[" (format nil "~{~A~^,~}" rows) "]"))
    (format t "   🔎 Search index: ~D posts~%" (length posts))))

;;; ─── Blog / llms-full sync guard ─────────────────────────────────────

(defun %href-slugs (path pattern rejected)
  "Distinct captured slugs in PATH matching PATTERN, minus REJECTED."
  (let ((seen '()))
    (ppcre:do-scans (match-start match-end reg-starts reg-ends pattern (read-text path))
      (declare (ignore match-start match-end))
      (let* ((start (aref reg-starts 0))
             (end (aref reg-ends 0))
             (slug (subseq (read-text path) start end)))
        (unless (or (member slug rejected :test #'string=)
                    (member slug seen :test #'string=))
          (push slug seen))))
    seen))

(defun assert-listings-in-sync! ()
  "Fail hard when blog.html and llms-full.txt cover different post sets."
  (let* ((blog-dir (repo-file "docs/blog/"))
         (extra (when (uiop:directory-exists-p blog-dir)
                  (mapcar #'read-text
                    (remove-if-not (lambda (f) (equal "html" (pathname-type f)))
                                   (uiop:directory-files blog-dir)))))
         (archive-html (apply #'cat (read-text (repo-file "docs/blog.html")) extra))
         (llms (read-text (repo-file "docs/llms-full.txt")))
         (arch '())
         (full '()))
    (ppcre:do-scans (ms me rs re "href=\"(/?)([A-Za-z0-9][A-Za-z0-9-]*)\"" archive-html)
      (declare (ignore ms me))
      (pushnew (subseq archive-html (aref rs 1) (aref re 1)) arch :test #'string=))
    (ppcre:do-scans (ms me rs re "https://nurazhar\\.com/([A-Za-z0-9][A-Za-z0-9-]*)(\\)|\\s)" llms)
      (declare (ignore ms me))
      (pushnew (subseq llms (aref rs 0) (aref re 0)) full :test #'string=))
    (setf arch (remove-if (lambda (s) (or (member s +non-post-html+ :test #'string=)
                                          (ppcre:scan "^tag-" s)))
                          arch))
    (setf full (remove-if (lambda (s) (member s '("agentic-ai-security" "hire") :test #'string=)) full))
    (let ((only-arch (set-difference arch full :test #'string=))
          (only-full (set-difference full arch :test #'string=)))
      (if (and (null only-arch) (null only-full))
          (format t "   🔒 Listings in sync: ~D posts in blog + llms-full.~%" (length arch))
          (progn
            (format t "   ❌ blog.html <-> llms-full.txt DIVERGED:~%")
            (dolist (s (sort only-arch #'string<)) (format t "      archive-only: ~A~%" s))
            (dolist (s (sort only-full #'string<)) (format t "      llms-only: ~A~%" s))
            (uiop:quit 1))))))

;;; ─── Tag pages ──────────────────────────────────────────────────────────

(defun generate-tag-pages (posts)
  "One page per tag. Returns the sorted tag list."
  (let ((tag-map (make-hash-table :test #'equal)))
    (dolist (p posts)
      (let ((tags (post-tags p)))
        (when tags
          (dolist (raw (ppcre:split "\\s*,\\s*" tags))
            (unless (string= raw "")
              (push p (gethash raw tag-map)))))))
    (let ((tags (sort (loop for k being the hash-keys of tag-map collect k) #'string<)))
      (dolist (tag tags)
        (format t "   🏷️  ~A~%" tag)
        (write-text (repo-file (cat "docs/" (tag-page-slug tag)))
                    (render-tag-html tag (sort (nreverse (gethash tag tag-map))
                                               #'string> :key (lambda (p) (or (post-date p) ""))))))
      (format t "   🏷️  Generated ~D tag pages~%" (length tags))
      tags)))

;;; ─── Diagram sweep ──────────────────────────────────────────────────────

(defun clean-stale-diagrams ()
  "Delete SVG files in docs/diagrams that no generated HTML references."
  (let ((dir (repo-file "docs/diagrams/"))
        (referenced (make-hash-table :test #'equal)))
    (when (uiop:directory-exists-p dir)
      (dolist (file (walk-files (repo-file "docs/")
                                :test (lambda (p) (string-equal (pathname-type p) "html"))))
        (let ((html (read-text file)))
          (ppcre:do-scans (ms me rs re "diagrams/([^\"'\\s>]+\\.svg)" html)
            (declare (ignore ms me))
            (setf (gethash (subseq html (aref rs 0) (aref re 0)) referenced) t))))
      (let ((stale '()))
        (dolist (svg (uiop:directory-files dir))
          (when (and (string-equal (pathname-type svg) "svg")
                     (not (gethash (cat (pathname-name svg) ".svg") referenced)))
            (push svg stale)))
        (dolist (f stale) (delete-file f))
        (when stale
          (format t "   🧹 Removed ~D stale diagram SVG(s) from docs/diagrams~%"
                  (length stale)))))))

;;; ─── Output directory ───────────────────────────────────────────────────

(defun %env (name)
  (let ((v (uiop:getenv name)))
    (and v (plusp (length v)) v)))

(defun subdirectories-deep (dir)
  (let ((out '()))
    (labels ((walk (d)
               (dolist (s (uiop:subdirectories d))
                 (push s out) (walk s))))
      (walk (uiop:ensure-directory-pathname dir)))
    out))

(defun clear-output-dir ()
  "Wipe docs/ unless an incremental build is allowed, leaving a marker while
the tree is incomplete so an aborted build never looks finished."
  (let* ((dir (repo-file "docs/"))
         (force (%env "FORCE_CLEAN"))
         (marker (repo-file "docs/.incomplete")))
    (when (and (file-exists-p marker) (not force))
      (format t "⛔ Aborted-build marker found in docs/ — refusing incremental, forcing clean.~%"))
    (if (and (not force) (uiop:directory-exists-p dir) (not (file-exists-p marker)))
        (format t "♻️  Reusing cached output (set FORCE_CLEAN=1 for a full rebuild)~%")
        (progn
          (when (uiop:directory-exists-p dir)
            (format t "🧹 Clearing docs/...~%")
            (dolist (f (walk-files dir)) (ignore-errors (delete-file f)))
            (dolist (d (sort (subdirectories-deep dir) #'>
                             :key (lambda (p) (length (namestring p)))))
              (ignore-errors (uiop:delete-empty-directory d))))
          (ensure-directories-exist (repo-file "docs/"))
          (write-text marker (princ-to-string (get-universal-time)))
          (format t "✅ Output directory ready.~%")))))

;;; ─── Discovery ──────────────────────────────────────────────────────────

(defun discover-posts ()
  "Every published post, newest first. Fails closed on parser divergence."
  (let* ((dir (repo-file (cat *src-dir* "/")))
         (files (remove-if-not
                 (lambda (p)
                   (let ((name (file-namestring p)))
                     (and (string-equal (pathname-type p) "md")
                          (not (char= (char name 0) #\.))
                          (not (member name +excluded-markdown+ :test #'string=)))))
                 (uiop:directory-files dir)))
         (posts '()))
    (dolist (f files)
      (let* ((p (parse-frontmatter f))
             (raw (read-text f)))
        (when (and (ppcre:scan "(?im)^Published:\\s*false\\s*$" raw)
                   (not (equal (post-published p) "false")))
          (error "Published:false ignored by frontmatter parser (envelope divergence): ~A" f))
        (unless (equal (post-published p) "false")
          (push p posts))))
    (setf posts (nreverse posts))
    (format t "📄 Found ~D markdown files, ~D published.~%" (length files) (length posts))
    (reverse (stable-sort posts (function string<) :key (lambda (p) (or (post-date p) "")))))) 

;;; ─── Per-post render ────────────────────────────────────────────────────

(defun render-one-post (post)
  (let* ((out (repo-file (cat "docs/" (post-slug post) ".html")))
         (src (repo-file (cat *src-dir* "/" (post-slug post) ".md")))
         (cache-hit (and (not (%env "FORCE_CLEAN"))
                         (file-exists-p out)
                         (file-exists-p src)
                         (>= (file-write-date out) (file-write-date src)))))
    (if cache-hit
        (with-print-lock (format t "   ⏭️  ~A (cached, mtime up-to-date)~%" (post-slug post)))
        (progn
          (with-print-lock (format t "   ✍️  ~A~%" (post-slug post)))
          (write-text out (render-post-html post))))))

(defun render-posts-parallel (posts)
  "Render every post with +MAX-BUILD-WORKERS+ threads; a failure aborts the build."
  (let* ((queue (copy-list posts))
         (lock (sb-thread:make-mutex :name "build-queue"))
         (failure nil)
         (workers '()))
    (dotimes (i +max-build-workers+)
      (push (sb-thread:make-thread
             (lambda ()
               (loop
                 (let ((post (sb-thread:with-mutex (lock) (pop queue))))
                   (unless post (return))
                   (handler-case (render-one-post post)
                     (error (e)
                       (sb-thread:with-mutex (lock)
                         (unless failure (setf failure (cons post e))))
                       (return))))))
             :name (format nil "build-~D" i))
            workers))
    (dolist (w workers) (sb-thread:join-thread w))
    (when failure
      (error "Post render failed, failing build closed: ~A (~A)"
             (post-slug (car failure)) (cdr failure)))))

;;; ─── Build ──────────────────────────────────────────────────────────────

(defun build ()
  (format t "🏗️  Building site...~%")
  (clear-output-dir)
  (format t "🎨 Rendering visual-explainer specs...~%")
  (render-ve-specs!)
  (let ((posts (discover-posts)))
    (format t "   ⚡ Rendering ~D post(s) × ~D workers...~%" (length posts) +max-build-workers+)
    (render-posts-parallel posts)
    (format t "   🏷️  Generating tag pages...~%")
    (let ((tags (generate-tag-pages posts)))
      (format t "   📋 Generating index...~%")
      (write-text (repo-file "docs/index.html") (render-index-html posts))
      (format t "   📚 Generating blog...~%")
      (generate-blog-pages posts)
      (format t "   🔎 Generating search index...~%")
      (write-search-index posts)
      (format t "   🛡️  Generating Agentic AI Security page...~%")
      (write-text (repo-file "docs/agentic-ai-security.html")
                  (render-agentic-ai-security-html))
      (format t "   💼 Generating Hire page...~%")
      (write-text (repo-file "docs/hire.html") (render-hire-html))
      (format t "   🚫 Generating 404...~%")
      (write-text (repo-file "docs/404.html") (render-404-html))
      (format t "   🔍 Generating SEO + LLM files...~%")
      (generate-sitemap posts tags)
      (generate-robots-txt)
      (generate-security-txt)
      (generate-llms-txt posts)
      (generate-llms-full-txt posts)
      (generate-rss-feed posts)
      (generate-pages-layer posts)
      (assert-listings-in-sync!)
      (format t "   📋 Root llms-full.txt synced~%")))
  (format t "📋 Copying assets...~%")
  (copy-assets)
  (clean-stale-diagrams)
  (stamp-version!)
  (delete-file-if-exists (repo-file "docs/.incomplete"))
  (format t "✅ Site built! Output in docs/~%"))
;;;; cli.lisp — one entry point for every site command.

(defun %usage ()
  (format t "~&site — nurazhar.com build system~%~
~%Usage: site <command> [args]~%~
~%  build                 render posts -> docs/ and stamp version.json~%~
~%  stamp                 rewrite docs/build.json at HEAD~%~
~%  validate-post <slug>  frontmatter, structure and diagram gates for one post~%~
~%  validate-links        every internal link resolves, no .html or .md targets~%~
~%  neutral-scan [slug]   blocklist fails, graylist warns~%~
~%  ip-leak-scan          tailnet IPs, ULA IPv6 and tailnet DNS in prose~%~
~%  guard-content         compensation, names, employer narratives, side work~%~
~%  pdpa-scan [slug]      PDPA Singapore scan via the local pdpa-sg engine~%~
~%  spellcheck [slug]     hunspell over prose with the repo allow-list~%~
~%  doctor [--strict]     repository health gate~%~
~%  check [slug]          preflight: gates for one post or the whole corpus~%~
~%  test                  full local test matrix~%~
~%  publish <slug>        gates -> build -> commit -> push -> deploy -> verify~%~
~%  -- GitHub Pages serves docs/ ; push and the workflow publishes it.~%~
  ~%"))

(defun %gate (name &rest args)
  "Call a gate that lives in the gates system, or report it as missing."
  (let ((fn (find-symbol (string-upcase name) :nurazhar.site)))
    (if (and fn (fboundp fn))
        (apply (symbol-function fn) args)
        (progn (format t "❌ gate not loaded: ~A~%" name) 1))))

(defun %arg (args) (first args))

(defun dispatch (command args)
  (cond
    ((null command) (%usage) 2)
    ((string= command "build") (build) 0)
    ((string= command "stamp") (stamp-version!) 0)
    ((string= command "validate-post") (%gate "GATE-VALIDATE-POST" (%arg args)))
    ((string= command "validate-links") (%gate "GATE-VALIDATE-LINKS"))
    ((string= command "neutral-scan") (%gate "GATE-NEUTRAL-SCAN" (%arg args)))
    ((string= command "ip-leak-scan") (%gate "GATE-IP-LEAK-SCAN"))
    ((string= command "guard-content") (%gate "GATE-GUARD-CONTENT"))
    ((string= command "pdpa-scan") (%gate "GATE-PDPA-SCAN" (%arg args)))
    ((string= command "spellcheck") (%gate "GATE-SPELLCHECK" (%arg args)))
    ((string= command "doctor") (%gate "GATE-DOCTOR" (and (member "--strict" args :test #'string=) t)))
    ((string= command "check") (%gate "GATE-CHECK" (%arg args) args))
    ((string= command "test") (%gate "GATE-TEST"))
    ((string= command "render-diagrams") (render-diagrams) 0)
    ((member command '("-h" "--help" "help") :test #'string=) (%usage) 0)
    (t (format t "❌ unknown command: ~A~%" command) (%usage) 2)))

(defun main (&rest argv)
  "Process entry point. ARGV defaults to the shell's command line."
  (let ((argv (or (and argv (first argv)) argv (uiop:command-line-arguments))))
    (setf *root* (uiop:getcwd))
    (handler-case
        (let ((code (dispatch (first argv) (rest argv))))
          (finish-output)
          code)
      (error (e)
        (format *error-output* "~&error: ~A~%" e)
        (finish-output)
        1))))

;;; ─── Authoring: re-render diagrams (needs node, never called by build) ──

(defun render-diagrams ()
  "Render every mermaid fence with Pele into site/assets/diagrams."
  (dolist (post (discover-posts))
    (let ((slug (slugify (post-slug post))) (n 0))
    (dolist (fence (mermaid-fences (post-content post)))
      (incf n)
      (destructuring-bind (full body) fence
        (declare (ignore full))
        (let ((svg (render-mermaid body (format nil "~A-~D" slug n))))
          (when svg
            (write-text (merge-pathnames (format nil "~A-~D.svg" slug n) (diagram-dir)) svg)
            (format t "   rendered ~A-~D~%" slug n)))))))
  (format t "diagrams done~%"))

;;; ─── GitHub Pages layer: .nojekyll, CNAME, redirect stubs, HTMX shell ──

(defun %redirect-rules ()
  "Parse site/assets/redirects.txt into (source . target) pairs."
  (let ((path (repo-file "site/assets/redirects.txt")))
    (when (file-exists-p path)
      (loop for line in (split-lines (read-text path))
            for t* = (trim line)
            when (and (plusp (length t*)) (not (char= (char t* 0) #\#)))
              collect (let ((parts (remove "" (ppcre:split "[\\t ]+" t*))))
                        (when (>= (length parts) 2)
                          (cons (first parts) (second parts))))))))

(defun generate-redirect-stubs ()
  "One meta-refresh page per legacy path; GitHub Pages has no rule engine."
  (let ((n 0) (dotted 0))
    (dolist (rule (%redirect-rules))
      (when rule
        (let* ((src (car rule)) (dst (cdr rule))
               (rel (string-left-trim
                     "/" (let ((s src))
                        (dolist (ext '(".html" ".md"))
        (when (search ext s) (setf s (subseq s 0 (search ext s)))))
                    s)))
               (out (repo-file (cat "docs/" rel ".html")))
               (body (cat "<!DOCTYPE html>"
                          "<html lang=\"en\"><head><meta charset=\"utf-8\" />"
                          "<title>Moved</title>"
                          "<link rel=\"canonical\" href=\"" *base-url* dst "\" />"
                          "<meta http-equiv=\"refresh\" content=\"0; url="
                          *base-url* dst " />"
                          "</head><body><p>This page moved to <a href=\""
                          *base-url* dst "\">" dst "</a>.</p></body></html>")))
          (ensure-directories-exist out)
          (if (file-exists-p out)
              (format t "   redirect ~A skipped: real page wins~%" rel)
              (write-text out body))
          (when (find #\. rel)
            (let ((idx (repo-file (cat "docs/" rel "/index.html"))))
              (ensure-directories-exist idx)
              (write-text idx body)
              (incf dotted)))
          (incf n))))
    (format t "   redirect stubs: ~D (plus ~D index form)~%" n dotted)))

(defun generate-fragments (posts)
  "One HTMX fragment per tag: the post list an hx-get swaps in."
  (let ((by-tag (make-hash-table :test #'equal)) (n 0))
    (dolist (post posts)
      (dolist (tag (ppcre:split "\\s*,\\s*" (or (post-tags post) "")))
        (unless (string= (trim tag) "")
          (push post (gethash (trim tag) by-tag)))))
    (loop for tag being the hash-keys of by-tag using (hash-value list)
          do (let* ((slug (tag-page-slug tag))
                    (name (if (search ".html" slug) slug (cat slug ".html")))
                    (out (repo-file (cat "docs/f/" name))))
               (ensure-directories-exist out)
               (write-text out
                 (cat "<ul class=\"post-list\">"
                      (with-output-to-string (o)
                        (dolist (p (sort (copy-list list) #'string< :key (lambda (x) (or (post-date x) ""))))
                          (write-string (cat "<li><a href=\"/" (post-slug p) "\">"
                                             (esc (post-title p)) "</a></li>") o)))
                      "</ul>"))
               (incf n)))
    (format t "   HTMX fragments: ~D~%" n)))

;;; ─── Shared page shell: boost, a11y, deferred htmx, search ──────────────

(defparameter +htmx-loader+
  "<script>!function(){var l=0;function b(){if(!l){l=1;var s=document.createElement('script');s.src='/htmx.min.js';s.defer=1;document.head.appendChild(s)}}['pointerover','focusin','touchstart','keydown'].forEach(function(e){document.addEventListener(e,b,{once:true,passive:true})});setTimeout(b,1500)}()</script>"
  "Loads the vendored htmx on first navigation intent, so a first paint never
   pays 16 KB of gzip for a boost that may not happen.")

(defun %nav-current-for (name)
  "Nav href that page NAME should mark aria-current on, or NIL."
  (cond ((equal name "blog.html") "/blog")
        ((equal name "hire.html") "/hire")
        ((equal name "agentic-ai-security.html") "/agentic-ai-security")
        (t nil)))

(defun %theme-head (html)
  "Put the theme script in <head> so a light-preferring reader never sees the
   dark default flash while the body parses."
  (if (search "prefers-color-scheme" html)
      html
      (let ((at (search "<head>" html)))
        (if at
            (concatenate 'string (subseq html 0 (+ at 6))
                         "<script>" +theme-toggle-script+ "</script>"
                         (subseq html (+ at 6)))
            html))))

(defun %shellify (html name)
  "One page through the shared shell: theme in head, boost, skip link, nav
   label, current page marker, deferred htmx, versioned search script."
  (let* ((html html)
         (h (%theme-head html))
         (h (if (search "<body hx-boost" h)
                h
                (replace-all "<body>" h "<body hx-boost=\"true\">")))
         (h (if (search "skip-link" h)
                h
                (replace-all "<body hx-boost=\"true\">" h
                             "<body hx-boost=\"true\"><a class=\"skip-link\" href=\"#main\">Skip to content</a>")))
         (h (replace-all "<nav class=\"nav\">" h "<nav class=\"nav\" aria-label=\"Main\">"))
         (h (let ((cur (when (and name) (%nav-current-for name))))
              (if cur
                  (replace-all (cat "<a class=\"nav-link\" href=\"" cur "\">") h
                               (cat "<a class=\"nav-link\" href=\"" cur "\" aria-current=\"page\">"))
                  h)))
         (h (replace-all "<script src=\"/htmx.min.js\" defer></script>" h +htmx-loader+))
         (h (if (search "htmx.min.js" h)
                h
                (replace-all "</body>" h (cat +htmx-loader+ "</body>"))))
         (h (if (search "search.js" h)
                h
                (replace-all "</body>" h
                             (cat "<script src=\"/search.js?v=" (build-id) "\" defer></script></body>")))))
    h))


(defun apply-htmx-shell ()
  "Pass every rendered page through the shared shell."
  (let ((n 0))
    (dolist (f (uiop:directory-files (repo-file (cat *out-dir* "/"))))
      (when (equal "html" (pathname-type f))
        (let* ((html (read-text f))
               (final (%shellify html (file-namestring f))))
          (unless (string= html final)
            (write-text f final)
            (incf n)))))
    ;; The blog lives one level down: same shell, same current-page marker.
    (let ((blog-dir (repo-file "docs/blog/")))
      (when (uiop:directory-exists-p blog-dir)
        (dolist (f (remove-if-not (lambda (p) (equal "html" (pathname-type p)))
                                 (uiop:directory-files blog-dir)))
          (let* ((html (read-text f))
                 (final (%shellify html "blog.html")))
            (unless (string= html final)
              (write-text f final)
              (incf n))))))
    (format t "   Shell applied to ~D page(s)~%" n)))

(defun generate-post-dir-stubs (posts)
  "Serve /slug/ as well as /slug: one index.html per post, a meta refresh."
  (let ((n 0))
    (dolist (p posts)
      (let ((idx (repo-file (cat "docs/" (post-slug p) "/index.html"))))
        (ensure-directories-exist idx)
        (write-text idx
          (cat "<!DOCTYPE html><html lang=\"en\"><head><meta charset=\"utf-8\" />"
               "<title>" (esc (post-title p)) "</title>"
               "<link rel=\"canonical\" href=\"" *base-url* "/" (post-slug p) "\" />"
               "<meta http-equiv=\"refresh\" content=\"0; url=" *base-url* "/" (post-slug p) "\" />"
               "</head><body><p><a href=\"/" (post-slug p) "\">" (esc (post-title p))
               "</a></p></body></html>"))
        (incf n)))
    (format t "   /slug/ index stubs: ~D~%" n)))

(defun generate-pages-layer (posts)
  "Everything GitHub Pages needs that Cloudflare used to supply."
  (write-text (repo-file "docs/.nojekyll") "")
  (write-text (repo-file "docs/CNAME") "nurazhar.com")
  (write-text (repo-file "CNAME") "nurazhar.com")
  (generate-redirect-stubs)
  (generate-fragments posts)
  (generate-post-dir-stubs posts)
  (apply-htmx-shell)
  (format t "   .nojekyll, CNAME, fragments and HTMX shell written~%"))

