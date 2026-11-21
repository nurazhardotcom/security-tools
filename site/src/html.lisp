;;;; html.lisp — the emission layer. Strings in, strings out; no pretty
;;;; printing, so the same input always produces the same bytes.
;;;;
;;;; Attributes are emitted in alphabetical order and void elements close as
;;;; " />", matching hiccup, so a transcription of a hiccup template produces
;;;; the same markup. Children are emitted verbatim: escape dynamic text with
;;;; ESC where hiccup would have escaped it.
(in-package #:nurazhar.site)

(defparameter +void-elements+
  '("area" "base" "br" "col" "command" "embed" "hr" "img" "input" "keygen"
    "link" "meta" "param" "source" "track" "wbr"))

(defun esc (value)
  "Escape for HTML text and attribute values, matching hiccup's escape set."
  (with-output-to-string (out)
    (loop for ch across (princ-to-string value)
          do (case ch
               (#\& (write-string "&amp;" out))
               (#\< (write-string "&lt;" out))
               (#\> (write-string "&gt;" out))
               (#\" (write-string "&quot;" out))
               (#\' (write-string "&apos;" out))
               (t (write-char ch out))))))

(defun cat (&rest parts)
  (with-output-to-string (out)
    (dolist (p parts) (princ p out))))

(defun %attrs (attrs)
  (with-output-to-string (out)
    (dolist (pair (sort (copy-list attrs) #'string<
                        :key (lambda (p) (string-downcase (string (car p))))))
        (let ((name (string (car pair)))
            (value (cdr pair)))
        (cond ((null value))
              ((eq value t) (format out " ~A" name))
              (t (format out " ~A=\"~A\"" name (esc value))))))))

(defun elem (name attrs &rest children)
  "Render an element. String children are emitted verbatim: escape them first."
  (if (member name +void-elements+ :test #'string-equal)
      (cat "<" name (%attrs attrs) " />")
      (cat "<" name (%attrs attrs) ">"
           (with-output-to-string (out) (dolist (c children) (princ c out)))
           "</" name ">")))

(defun void-elem (name &rest attrs)
  (cat "<" name (%attrs attrs) " />"))
;;;; mermaid.lisp — diagram rendering through Pele (Mermaid -> SVG).
;;;;
;;;; Diagrams are Mermaid source inside a ```mermaid fence. The build renders
;;;; each fence to inline SVG with lisp/js/pele-render.mjs, so the published
;;;; tree stays static and no browser is needed at build time.

(defparameter +mermaid-fence+
  "(?s)```mermaid[ \\t]*\\r?\\n(.*?)```"
  "A ```mermaid fence and its body, body in capture group 1.")

(defun pele-renderer-path ()
  "The offline Mermaid renderer, used only by site render-diagrams."
  (repo-file "site/assets/pele-render.mjs"))

(defun render-mermaid (source &optional (id-prefix "diagram"))
  "Render Mermaid SOURCE to SVG through Pele. Authoring path only."
  (multiple-value-bind (out err code)
      (run "node" (list (namestring (pele-renderer-path)) id-prefix) :input source)
    (if (zerop code)
        (trim out)
        (progn
          (format t "Pele render failed (~A): ~A~%" id-prefix (trim err))
          nil))))

(defun mermaid-markup (svg)
  "The published wrapper for one diagram, on a single line so the block
renderer emits it verbatim."
  (let ((flat (with-output-to-string (o)
                (loop for c across svg
                      do (write-char (if (member c '(#\Newline #\Return)) #\Space c) o)))))
    (cat "<figure class=\"pele-diagram\">" flat "</figure>")))

(defun diagram-dir ()
  (repo-file "site/assets/diagrams/"))

(defun diagram-svg (slug n)
  "The committed SVG for fence N of SLUG, or NIL."
  (let ((p (merge-pathnames (format nil "~A-~D.svg" (slugify slug) n) (diagram-dir))))
    (when (probe-file p) (read-text p))))

(defun mermaid-fences (markdown)
  "Every ```mermaid fence in MARKDOWN as (full-text body) pairs, in order."
  (let ((fences '())
        (pos 0)
        (open "```mermaid")
        (close "```"))
    (loop
      (let ((start (search open markdown :start2 pos)))
        (unless start (return (nreverse fences)))
        (let ((body-start (search (string #\Newline) markdown
                                  :start2 (+ start (length open)))))
          (unless body-start (return (nreverse fences)))
          (let ((end (search close markdown :start2 (1+ body-start))))
            (unless end (return (nreverse fences)))
            (push (list (subseq markdown start (+ end (length close)))
                        (subseq markdown (1+ body-start) end))
                  fences)
            (setf pos (+ end (length close)))))))))

(defun replace-first-text (haystack needle replacement)
  (let ((at (search needle haystack :test #'char=)))
    (if at
        (cat (subseq haystack 0 at) replacement (subseq haystack (+ at (length needle))))
        haystack)))

(defun process-mermaid-blocks (slug markdown-content)
  "Replace every mermaid fence with its committed SVG. A fence without a
committed diagram is left as source so the gap is visible, never silent."
  (if (null markdown-content)
      ""
      (let ((content markdown-content) (n 0))
        (dolist (fence (mermaid-fences markdown-content) content)
          (incf n)
          (destructuring-bind (full body) fence
            (declare (ignore body))
            (let ((svg (diagram-svg slug n)))
              (if svg
                  (setf content (replace-first-text content full (mermaid-markup svg)))
                  (format *error-output* "no committed diagram: ~A-~D~%" slug n))))))))

;;;; ve.lisp — the visual-explainer pipeline: render the specs, expand the
;;;; fences.
;;;;
;;;; Every posts/<slug>.ve/<name>.json spec is rendered through the
;;;; visual-explainer quick renderer at build time, exactly as archify specs
;;;; are compiled. Doing it inside the build (rather than as a separate
;;;; `bb ve:render` step) is what makes a FORCE_CLEAN rebuild self-sufficient:
;;;; clear-output wipes docs/, including any previously rendered VE
;;;; artifact, so a build-time render is the only way a `ve` fence can ever
;;;; resolve.
;;;;
;;;; A spec carrying a "flow" section is skipped with a warning, not
;;;; rendered: VE's quick renderer draws a CSS card grid rather than a
;;;; topology diagram. validate-post Check 3g is the hard gate; this is the
;;;; belt-and-braces skip so a build can never emit a degraded diagram.

(defun %inject-noindex (html)
  "Splice the noindex robots meta before </head>. Idempotent when a robots
   meta is already present; no-op without a closing head tag."
  (let ((at (search "</head>" html)))
    (if (or (search "name=\"robots\"" html) (null at))
        html
        (concatenate (quote string)
                     (subseq html 0 at)
                     "<meta name=\"robots\" content=\"noindex, follow\" />"
                     (subseq html at)))))

;;; ── Renderer and spec discovery ─────────────────────────────────────────

(defun ve-renderer-path ()
  "First existing quick-renderer script: the operator install, then the repo
copy. NIL when neither exists, which keeps ve fences literal."
  (let ((home (or (uiop:getenv "HOME")
                  (string-right-trim "/"
                                     (namestring (user-homedir-pathname))))))
    (find-if #'file-exists-p
             (list (cat home
                        "/.config/opencode/skills/visual-explainer/quick/render.mjs")
                   "skills/visual-explainer/quick/render.mjs"))))

(defun ve-specs ()
  "Every *.json directly inside a posts/*.ve/ directory."
  (remove-if-not
   (lambda (file)
     (let ((parent (car (last (pathname-directory file)))))
       (and (ppcre:scan "\\.json$" (file-namestring file))
            (stringp parent)
            (ppcre:scan "\\.ve$" parent))))
   (walk-files (repo-file *src-dir*))))

(defun spec-has-flow-p (file)
  "True when the spec text carries a `flow` section: topology belongs to
archify, and VE's quick renderer would degrade it to a card grid."
  (handler-case
      (not (null (ppcre:scan "(?s)\"flow\"\\s*:" (read-text file))))
    (error () nil)))

;;; ── Rendering ───────────────────────────────────────────────────────────

(defun render-ve-spec! (renderer file)
  "Render one spec through RENDERER into docs/diagrams. Returns the
out-dir-relative artifact path on success, NIL on failure."
  (let* ((parent (car (last (pathname-directory (pathname file)))))
         (slug (replace-all "^\\d{4}-\\d{2}-\\d{2}-"
                            (replace-all "\\.ve$" parent "")
                            ""))
         (name (replace-all "\\.json$" (file-namestring file) ""))
         (html-rel (format nil "diagrams/~A-ve-~A.html" slug name))
         (artifact (repo-file (format nil "~A/~A" *out-dir* html-rel)))
         (tmp (repo-file (cat (namestring artifact) ".tmp"))))
    (ensure-directories-exist artifact)
    (multiple-value-bind (out err code)
        (handler-case (run "node" (list renderer (namestring file) (namestring tmp)))
          (error (e) (values "" (princ-to-string e) 1)))
      (declare (ignore out))
      (if (and (zerop code)
               (probe-file tmp)
               (plusp (with-open-file (s tmp) (file-length s))))
          (progn
            (delete-file-if-exists artifact)
            (rename-file tmp artifact)
            ;; Same reasoning as archify viewer pages: a VE artifact is an app
            ;; shell reached via iframe from the post, not standalone content.
            ;; noindex, follow keeps it out of the index without leaking link
            ;; equity.
            (write-text artifact (%inject-noindex (read-text artifact)))
            html-rel)
          (progn
            (delete-file-if-exists tmp)
              (format t "⚠️  visual-explainer render failed for ~A ~A~%"
                      (enough-namestring file (uiop:ensure-directory-pathname *root*))
                      err)
            nil)))))

(defun render-ve-specs! ()
  "Render every VE spec into docs/diagrams. Called first in the build,
before posts are rendered, because clear-output wipes docs/."
  (let ((renderer (ve-renderer-path)))
    (if renderer
        (let ((rendered 0)
              (skipped 0))
          (ensure-directories-exist
           (repo-file (format nil "~A/diagrams/" *out-dir*)))
          (dolist (file (sort (copy-list (ve-specs)) #'string<
                              :key #'namestring))
            (if (spec-has-flow-p file)
                (progn
                  (incf skipped)
                    (format t "⚠️  ve spec has a `flow` section (topology belongs to archify), skipped: ~A~%"
                            (enough-namestring file
                                              (uiop:ensure-directory-pathname *root*))))
                (when (render-ve-spec! renderer file) (incf rendered))))
          (format t "🎨 visual-explainer: ~D spec(s) rendered~@[~A~]~%"
                  rendered
                  (when (plusp skipped)
                    (format nil ", ~D skipped (flow → archify)" skipped))))
        (format t "ℹ️  visual-explainer renderer not found — ve fences stay literal (install to ~~/.config/opencode/skills/visual-explainer)~%"))))

;;; ── Fence expansion ─────────────────────────────────────────────────────
;;
;; A `ve` fence names a posts/<slug>.ve/<name>.json spec rendered into
;; docs/diagrams/<slug>-ve-<name>.html. VE owns the prose layer only; a spec
;; with a `flow` section is rejected upstream by validate-post Check 3g,
;; because VE's quick renderer emits a CSS card grid rather than a topology
;; diagram. The embed shape mirrors archify so both engines read identically
;; in a post body.
;;
;; Missing artifact = keep the fence as literal text (loud, not silent),
;; mirroring how a failed archify compile leaves its block in place.

(defun process-ve-blocks (slug markdown-content)
  "Replace every ```ve fence in MARKDOWN-CONTENT with an iframe embed of its
rendered artifact, or leave the fence untouched when the artifact is absent."
  (if (null markdown-content)
      ""
      (let ((pattern "```ve\\s*([\\s\\S]*?)\\n```"))
        (labels ((replace-first-literal (text needle replacement)
                   (let ((pos (search needle text :test #'char=)))
                     (if pos
                         (cat (subseq text 0 pos) replacement
                              (subseq text (+ pos (length needle))))
                         text))))
          (loop with content = markdown-content
                for (start end) on (ppcre:all-matches pattern markdown-content)
                  by #'cddr
                while start
                do (let* ((full (subseq markdown-content start end))
                          (ir-rel (trim (aref (nth-value 1 (ppcre:scan-to-strings
                                                            pattern full))
                                              0)))
                          (base (replace-all "\\.json$" ir-rel ""))
                          (parts (ppcre:split "/" base))
                          (slug (replace-all "^\\d{4}-\\d{2}-\\d{2}-"
                                             (replace-all "\\.ve$" (first parts) "")
                                             ""))
                          (name (or (second parts) ""))
                          (html-rel (format nil "diagrams/~A-ve-~A.html" slug name))
                          (artifact (repo-file (format nil "~A/~A"
                                                       *out-dir* html-rel)))
                          (replacement
                            (if (probe-file artifact)
                                (cat (format nil "~%~%")
                                     "<div class=\"archify-diagram ve-diagram\">"
                                     "<iframe src=\"" html-rel "\" loading=\"lazy\" "
                                     "title=\"Visual summary (opens full view via link below)\" "
                                     "referrerpolicy=\"strict-origin-when-cross-origin\"></iframe>"
                                     "<p class=\"archify-full\"><a href=\"" html-rel
                                     "\">Open full view</a></p>"
                                     "</div>"
                                     (format nil "~%~%"))
                                full)))
                     (setf content (replace-first-literal content full replacement)))
                finally (return content))))))

