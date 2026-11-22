;;;; templates.lisp — the page renderers.
;;;;
;;;; Transcribed from src/site/fabricate/dev/templates.clj. Each function
;;;; returns one complete HTML document; the emitted tree must produce the
;;;; same bytes, so `diff` against a Babashka-built docs/ is the test.
(in-package #:nurazhar.site)

;;; ── Emission helpers ─────────────────────────────────────────────────────

(defun %el (name attrs &rest children)
  "ELEM, with child lists spliced and NIL children dropped: hiccup renders a
   sequence's elements inline and nothing at all for a nil branch."
  (apply #'elem name attrs
         (loop for child in children
               if (listp child) append (remove nil child)
               else unless (null child) collect child)))

(defun %splice-raw (page-html body-html)
  "Put BODY-HTML where PAGE-HTML carries the %%RAW_CONTENT%% marker. The
   marker is the one place a rendered markdown body bypasses escaping."
  (let ((parts (ppcre:split "%%RAW_CONTENT%%" page-html :limit 2)))
    (if (= 2 (length parts))
        (cat (first parts) body-html (second parts))
        page-html)))

(defun %tag-list (tags)
  "Frontmatter tag string -> list of trimmed tags. ppcre:split drops trailing
   empty fields exactly like Clojure's str/split."
  (mapcar #'trim (ppcre:split "," tags)))

(defun %json-object-p (x)
  "True when X is a JSON object: an alist whose first key is a string. A
   sequence of objects does not qualify, its first element is a cons pair."
  (and (consp x) (consp (car x)) (stringp (caar x))))

(defparameter +doctype+ (format nil "<!DOCTYPE html>~%")
  "Document prologue: a real newline follows it, and no other whitespace
   separates the elements of a page.")
(defparameter +theme-toggle-script+
  "function toggleTheme(){var e=document.documentElement.getAttribute('data-theme');var n=e==='dark'?'light':'dark';document.documentElement.setAttribute('data-theme',n);localStorage.setItem('theme',n);updateThemeToggleAria(n)}function updateThemeToggleAria(t){var btn=document.getElementById('theme-toggle');if(btn){btn.setAttribute('aria-pressed',t==='dark'?'true':'false');btn.setAttribute('aria-label',t==='dark'?'Switch to light theme':'Switch to dark theme')}}updateThemeToggleAria(document.documentElement.getAttribute('data-theme'));"
  "Inline theme script carried by every page: toggle plus aria upkeep.")

;;; ── Tag pages and canonical URLs ─────────────────────────────────────────

(defun tag-page-slug (tag)
  "Filename for a tag archive page (on-disk name keeps .html; emitted URLs
   use tag-page-path)."
  (cat "tag-" (slugify tag) ".html"))

(defun tag-page-path (tag)
  "Extensionless URL path for a tag archive page."
  (cat "tag-" (slugify tag)))

(defun stamp-version! ()
  "Write docs/build.json proving WHICH commit the tree holds: short HEAD,
   dirty flag from git status, build instant. Single source of truth - called
   by the build AND by the publish restamp, since the build stamp predates the
   publish commit."
  (let* ((rev (sh-out "git" "rev-parse" "--short" "HEAD"))
         (dirty (plusp (length (sh-out "git" "status" "--short"))))
         (built-at (head-commit-timestamp)))
    (let ((stamp (cat "{\"commit\":\"" rev "\",\"dirty\":"
                      (if dirty "true" "false")
                      ",\"built_at\":\"" built-at "\"}")))
      ;; docs/version.json is the name gate-test and the live doctor probe
      ;; read; it is the identical stamp under the published path.
      (dolist (name '("build.json" "version.json"))
        (write-text (repo-file (cat *out-dir* "/" name)) stamp)))
    (format t "   🏷️  build.json stamped at ~A~@[ (DIRTY TREE)~]~%"
            rev (and dirty " (DIRTY TREE)"))))

(defun post-url (slug)
  "Full canonical URL for a post, extensionless: Pages serves foo.html at
   /foo and 308-redirects /foo.html, so a .html canonical is a redirecting
   canonical. Files on disk keep their .html names."
  (cat *base-url* "/" slug))

(defun post-guid (slug)
  "Stable RSS guid for a post. Keeps the legacy .html form forever: guids are
   opaque reader-side IDs and must never change, or every subscriber sees all
   items resurface as unread."
  (cat *base-url* "/" slug ".html"))

;;; ── Shared head snippets ─────────────────────────────────────────────────

(defparameter +min-indexed-tag-posts+ 3
  "Tag pages with fewer posts than this are crawl-budget thin content:
   noindexed and dropped from sitemap.xml.")

(defparameter *og-image-alt*
  "Nur Azhar — IAM, PAM and NHI verification in Common Lisp on SBCL"
  "og:image:alt default; a page presenting another positioning binds it.")

(defun common-head (title description url &optional robots)
  "Common <head> elements shared between index and post pages."
  (%el "head" nil
       (void-elem "meta" '("charset" . "UTF-8"))
       (void-elem "meta" '("name" . "viewport")
                  '("content" . "width=device-width, initial-scale=1.0"))
       (when robots
         (void-elem "meta" '("name" . "robots") (cons "content" robots)))
       (void-elem "meta" '("name" . "theme-color") '("content" . "#09090b"))
       (void-elem "meta" '("name" . "color-scheme") '("content" . "dark light"))
       ;; Revalidate on every load so template/CSS changes appear immediately;
       ;; asset files rely on query-string cache busting instead.
       (void-elem "meta" '("http-equiv" . "Cache-Control")
                  '("content" . "no-cache, must-revalidate"))
       (%el "title" nil title)
       (void-elem "meta" '("name" . "description") (cons "content" description))
       (void-elem "link" '("rel" . "canonical") (cons "href" url))
       (void-elem "link" '("rel" . "author")
                  (cons "href" (cat *base-url* "/humans.txt")))
       ;; Google Fonts preconnect: no render-blocking @import chain.
       (void-elem "link" '("rel" . "preconnect")
                  '("href" . "https://fonts.googleapis.com"))
       (void-elem "link" '("rel" . "preconnect")
                  '("href" . "https://fonts.gstatic.com")
                  '("crossorigin" . "anonymous"))
       (void-elem "link" '("rel" . "stylesheet")
                  '("href" . "https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&family=JetBrains+Mono:wght@400;500&display=swap"))
       ;; Open Graph
       (void-elem "meta" '("property" . "og:title") (cons "content" title))
       (void-elem "meta" '("property" . "og:description")
                  (cons "content" description))
       (void-elem "meta" '("property" . "og:url") (cons "content" url))
       (void-elem "meta" '("property" . "og:type") '("content" . "website"))
       (void-elem "meta" '("property" . "og:site_name")
                  '("content" . "nurazhar.com"))
       (void-elem "meta" '("property" . "og:image")
                  (cons "content" (cat *base-url* "/og.png")))
       (void-elem "meta" '("property" . "og:image:width") '("content" . "1200"))
       (void-elem "meta" '("property" . "og:image:height") '("content" . "630"))
       (void-elem "meta" '("property" . "og:image:alt")
                  (cons "content" *og-image-alt*))
       ;; Twitter Card
       (void-elem "meta" '("name" . "twitter:card")
                  '("content" . "summary_large_image"))
       (void-elem "meta" '("name" . "twitter:image")
                  (cons "content" (cat *base-url* "/og.png")))
       (void-elem "meta" '("name" . "twitter:title") (cons "content" title))
       (void-elem "meta" '("name" . "twitter:description")
                  (cons "content" description))
       ;; CSS with a build-specific query string to bust the edge cache.
         (void-elem "link" '("rel" . "stylesheet")
                    (cons "href" (cat "styles.css?v=" (build-id))))
       ;; Immediate theme initialisation (no FOUC), dark-first.
       (%el "script" nil
            "var t=localStorage.getItem('theme')||'dark';document.documentElement.setAttribute('data-theme',t)")
       ;; RSS
       (void-elem "link" '("rel" . "alternate")
                  '("type" . "application/rss+xml")
                  '("title" . "nurazhar.com RSS Feed")
                  (cons "href" (cat *base-url* "/feed.xml")))))

;;; ── JSON-LD ──────────────────────────────────────────────────────────────

(defun escape-json-str (s)
  "Escape a string for JSON."
  (replace-all "\"" s "\\\\\""))

(defun %json-value (x)
  "JSON text for X: strings, numbers, objects (alists), sequences (lists).
   NIL becomes an empty quoted string, matching Clojure's (str nil) fallback."
  (cond
    ((stringp x) (cat "\"" (escape-json-str x) "\""))
    ((numberp x) (princ-to-string x))
    ((eq x t) "true")
    ((null x) "\"\"")
    ((%json-object-p x)
     (cat "{"
          (join (mapcar (lambda (pair)
                          (cat "\"" (car pair) "\":" (%json-value (cdr pair))))
                        x)
                ",")
          "}"))
    ((listp x) (cat "[" (join (mapcar #'%json-value x) ",") "]"))
    (t (cat "\"" (princ-to-string x) "\""))))

(defun json-ld-script (m)
  "JSON-LD script tag from M. Maps are alists of (key . value), keys are
   stringified but never escaped, like clojure.walk/stringify-keys + name."
  (cat "<script type=\"application/ld+json\">" (%json-value m) "</script>"))

;;; ── Shared social links ──────────────────────────────────────────────────

(defun social-link (href label svg)
  "A single social icon link."
  (%el "a" (list (cons "href" href)
                  '("target" . "_blank")
                  '("rel" . "noopener noreferrer")
                  '("class" . "social-link")
                  (cons "title" label)
                  (cons "aria-label" label))
       svg))

(defun theme-toggle ()
  "Theme toggle button shared across layouts."
  (%el "button" '( ("class" . "theme-toggle") ("id" . "theme-toggle")
                    ("onclick" . "toggleTheme()")
                    ("title" . "Toggle dark mode")
                    ("aria-label" . "Toggle theme")
                    ("aria-pressed" . "false"))
       (%el "span" '( ("class" . "icon-sun")) "Light")
       (%el "span" '( ("class" . "icon-moon")) "Dark")))

(defparameter +github-icon+
  "<svg aria-hidden=\"true\" fill=\"currentColor\" height=\"20\" viewBox=\"0 0 24 24\" width=\"20\"><path d=\"M12 .297c-6.63 0-12 5.373-12 12 0 5.303 3.438 9.8 8.205 11.385.6.113.82-.258.82-.577 0-.285-.01-1.04-.015-2.04-3.338.724-4.042-1.61-4.042-1.61C4.422 18.07 3.633 17.7 3.633 17.7c-1.087-.744.084-.729.084-.729 1.205.084 1.838 1.236 1.838 1.236 1.07 1.835 2.809 1.305 3.495.998.108-.776.417-1.305.76-1.605-2.665-.3-5.466-1.332-5.466-5.93 0-1.31.465-2.38 1.235-3.22-.135-.303-.54-1.523.105-3.176 0 0 1.005-.322 3.3 1.23.96-.267 1.98-.399 3-.405 1.02.006 2.04.138 3 .405 2.28-1.552 3.285-1.23 3.285-1.23.645 1.653.24 2.873.12 3.176.765.84 1.23 1.91 1.23 3.22 0 4.61-2.805 5.625-5.475 5.92.42.36.81 1.096.81 2.22 0 1.606-.015 2.896-.015 3.286 0 .315.21.69.825.57C20.565 22.092 24 17.592 24 12.297c0-6.627-5.373-12-12-12\"></path></svg>"
  "GitHub mark. Literal markup because the emitter lowercases attribute
   names and SVG needs camelCase viewBox.")

(defparameter +linkedin-icon+
  "<svg aria-hidden=\"true\" fill=\"currentColor\" height=\"20\" viewBox=\"0 0 24 24\" width=\"20\"><path d=\"M20.447 20.452h-3.554v-5.569c0-1.328-.027-3.037-1.852-3.037-1.853 0-2.136 1.445-2.136 2.939v5.667H9.351V9h3.414v1.561h.046c.477-.9 1.637-1.85 3.37-1.85 3.601 0 4.267 2.37 4.267 5.455v6.286zM5.337 7.433c-1.144 0-2.063-.926-2.063-2.065 0-1.138.92-2.063 2.063-2.063 1.14 0 2.064.925 2.064 2.063 0 1.139-.925 2.065-2.064 2.065zm1.782 13.019H3.555V9h3.564v11.452zM22.225 0H1.771C.792 0 0 .774 0 1.729v20.542C0 23.227.792 24 1.771 24h20.451C23.2 24 24 23.227 24 22.271V1.729C24 .774 23.2 0 22.222 0h.003z\"></path></svg>"
  "LinkedIn mark. Literal markup for the same reason as the GitHub icon.")

(defun social-links ()
  "Social icon links (GitHub, LinkedIn). Add a new link here."
  (%el "div" '( ("style" . "display: flex; gap: 12px; align-items: center;"))
       (social-link "https://github.com/nurazhardotcom" "GitHub" +github-icon+)
       (social-link "https://www.linkedin.com/in/nur-azhar" "LinkedIn" +linkedin-icon+)))

(defun right-nav ()
  "Right-side nav containing theme toggle and social icon links."
  (%el "div" '( ("style" . "display: flex; gap: 12px; align-items: center;"))
       (theme-toggle)
       (social-links)))

;;; ── Single post ──────────────────────────────────────────────────────────

(defun render-post-html (post)
  "Render POST as a single blog post page."
  (let* ((slug (post-slug post))
         (title (post-title post))
         (description (post-description post))
         (tags (post-tags post))
         (processed-content (process-ve-blocks
                             slug
                             (process-mermaid-blocks slug (post-content post))))
         (body-html (markdown->html processed-content))
         (tag-list (when tags (%tag-list tags)))
         (url (post-url slug))
         (page-title (cat title " — nurazhar.com"))
         (json-ld-data (list (cons "@context" "https://schema.org")
                             (cons "@type" "Article")
                             (cons "headline" title)
                             (cons "description" description)
                             (cons "author"
                                   (list (list (cons "@type" "Person")
                                               (cons "name" "Nur Azhar")
                                               (cons "url" (cat *base-url* "/")))))
                             (cons "url" url)))
         (page-html
           (cat +doctype+
                (%el "html" '( ("lang" . "en"))
                     (common-head page-title description url)
                     (%el "body" nil
                          ;; JSON-LD sits in the body so the document stays valid.
                          (json-ld-script json-ld-data)
                          (%el "nav" '( ("class" . "nav"))
                               (%el "a" '( ("href" . "/") ("class" . "nav-link"))
                                    "← Home")
                               (right-nav))
                          (%el "article" '( ("class" . "post"))
                               (%el "header" '( ("class" . "post-header"))
                                    (%el "h1" '( ("class" . "post-title")) title)
                                    (%el "div" '( ("class" . "post-meta"))
                                         (%el "span" '( ("class" . "post-author"))
                                              "By Nur Azhar")
                                         (when (car tag-list)
                                           (apply #'%el "span"
                                                  '( ("class" . "post-tags"))
                                                  (mapcar (lambda (tag)
                                                            (%el "a"
                                                                 (list (cons "href" (tag-page-path tag))
                                                                       '("class" . "post-tag"))
                                                                 tag))
                                                          tag-list)))))
                               (%el "div" '( ("class" . "post-content"))
                                    "%%RAW_CONTENT%%"))
                          (%el "footer" '( ("class" . "post-footer"))
                               (%el "p" nil "© 2026 nurazhar.com"))
                          (%el "script" nil +theme-toggle-script+))))))
    (%splice-raw page-html body-html)))

;;; ── Index page (technical + engagement surface) ─────────────────────────
;;;
;;; Matter-of-fact surface: what is engineered, in what language, in which
;;; repository, and how to engage. No biography, no direction-of-travel copy.

(defparameter +hero-badges+
  '("100% Common Lisp + SBCL"
    "security-tools + pdpa-sg — one monolithic repository"
    "Remote-first · Asynchronous · EOR or Nusantara LLC (New Mexico) B2B"))

(defparameter +capability-areas+
  '((("n" . "01")
     ("title" . "Privileged Access & Boundary Checks")
     ("meta" . "CyberArk PAM · Microsoft Entra ID · Active Directory · SBCL")
     ("body" . "Operational context — safe and vault access, recorded-session review, privileged recertification, MFA and directory access administration — expressed as deterministic checks: privileged-account state, recertification evidence, and access-boundary invariants verified by an SBCL analyzer in security-tools."))
    (("n" . "02")
     ("title" . "Non-Human Identity (NHI) & Access Audits")
     ("meta" . "service accounts · agent identities · tokens · scopes · lifetimes")
     ("body" . "Machine and agent credentials audited in Common Lisp on SBCL: token scope and audience, credential lifetime and expiry, rotation state, and least-privilege drift across service accounts, automation identities and agents."))
    (("n" . "03")
     ("title" . "Compliance & Data Boundaries")
     ("meta" . "pdpa-sg · PDPA Singapore · NRIC and PII checks")
     ("body" . "pdpa-sg runs PDPA Singapore data-boundary checks — NRIC Mod-11 validation, PII detection and redaction — integrated into the monolithic security-tools repository and run as a build gate, so compliance evidence and identity evidence come from one source tree."))))

(defparameter +repositories+
  '((("name" . "security-tools")
     ("desc" . "Monolithic IAM / PAM / NHI toolkit: deterministic analyzers in Common Lisp on SBCL — identity lifecycle, federation trust, credential proofs, secret and lease hygiene, mesh ACL boundaries, just-in-time privilege, access review, finding triage, policy tickets and role matching. One command registry defines the CLI, help text, report catalog and sample for every command.")
     ("outcome" . "Build: sbcl --script bin/security-tools · zero third-party Lisp dependencies.")
     ("url" . "https://github.com/nurazhardotcom/security-tools"))
    (("name" . "pdpa-sg")
     ("desc" . "PDPA Singapore compliance checks for data boundaries: NRIC Mod-11 scanning, PII detection and redaction, SARIF/JSON/HTML output, CI gate. Integrated with the security-tools repository rather than a separate pipeline.")
     ("outcome" . "Runs as a gate over this site and over security-tools artifacts.")
     ("url" . "https://github.com/nurazhardotcom/pdpa-sg"))))

(defun %faq-entity (question answer)
  "One FAQPage mainEntity entry."
  (list (cons "@type" "Question")
        (cons "name" question)
        (cons "acceptedAnswer"
              (list (cons "@type" "Answer") (cons "text" answer)))))

(defun render-index-html (posts)
  "Render the landing page: hero, core capabilities, repositories and archive,
   contact. Full post index lives on /archive."
  (let* ((title "Nur Azhar — IAM, PAM and NHI Verification in Common Lisp")
         (description "IAM, PAM, access-boundary and Non-Human Identity (NHI) verification engineering in 100% Common Lisp on SBCL: the security-tools analyzer toolkit and the pdpa-sg PDPA Singapore checks in one monolithic repository, with CyberArk PAM, Microsoft Entra ID and Active Directory operational context. Remote-first / asynchronous work, EOR, or B2B via Nusantara LLC (New Mexico). Contact: career@nurazhar.com.")
         (url (cat *base-url* "/"))
         (json-ld-data
   (list
    (list (cons "@context" "https://schema.org")
                  (cons "@type" "Person")
                  (cons "name" "Nur Azhar")
                  (cons "jobTitle" "IAM / PAM / NHI Verification Engineer — Common Lisp, SBCL")
                  (cons "description" description)
                  (cons "url" url)
                  (cons "email" "career@nurazhar.com")
                  (cons "sameAs" (list "https://github.com/nurazhardotcom"
                                        "https://www.linkedin.com/in/nur-azhar"))
                  (cons "knowsAbout"
                        (list "Identity and Access Management" "Privileged Access Management"
                              "Non-Human Identity" "Access Boundaries"
                              "Common Lisp" "SBCL" "CyberArk PAM" "Microsoft Entra ID"
                              "Active Directory" "OIDC" "SCIM" "SPIFFE"
                              "PDPA Singapore" "Deterministic Verification")))
            (list (cons "@context" "https://schema.org")
                  (cons "@type" "Blog")
                  (cons "name" title)
                  (cons "description" description)
                  (cons "url" url))
            (list (cons "@context" "https://schema.org")
                  (cons "@type" "FAQPage")
                  (cons "mainEntity"
                        (list
                         (%faq-entity
                          "What does the engineering cover?"
                          "IAM, PAM, access-boundary and Non-Human Identity (NHI) verification: privileged-access and boundary checks, machine and agent credential audits (scope, lifetime, rotation, least privilege), and PDPA Singapore data-boundary checks — implemented in Common Lisp on SBCL in the security-tools repository, alongside pdpa-sg.")
                         (%faq-entity
                          "What is in security-tools?"
                          "A single monolithic repository of deterministic IAM, PAM and NHI analyzers written in Common Lisp for SBCL: identity lifecycle, federation trust, credential proofs, secret and lease hygiene, mesh ACL boundaries, just-in-time privilege, access review, finding triage, policy tickets and role matching. One command registry defines the CLI, help text, report catalog and sample for every command, with no third-party Lisp dependencies.")
                         (%faq-entity
                          "What operational background supports the code?"
                          "CyberArk PAM operations — safe/vault access, recorded-session review and privileged recertification — with Microsoft Entra ID and Active Directory access administration and MFA. The code formalises those checks so they run deterministically rather than by manual review.")
                         (%faq-entity
                          "How do engagements work?"
                          "Remote-first and asynchronous, either as an EOR engagement or a B2B contract through Nusantara LLC (New Mexico). Email career@nurazhar.com with the scope and the systems involved.")))))))
    (cat +doctype+
         (%el "html" '( ("lang" . "en"))
              (let ((*og-image-alt*
                      "Nur Azhar — IAM, PAM and NHI verification in Common Lisp on SBCL"))
                (common-head title description url))
              (%el "body" nil
                   ;; JSON-LD sits in the body so the document stays valid.
                   (json-ld-script json-ld-data)
                   (%el "nav" '( ("class" . "nav"))
                        (%el "div" '( ("class" . "nav-left"))
                             (%el "a" '( ("href" . "/") ("class" . "brand-link"))
                                  "nurazhar")
                             (%el "div" '( ("class" . "nav-links"))
                                  (%el "a" '( ("href" . "archive") ("class" . "nav-link"))
                                       "Archive")
                                  (%el "a" '( ("href" . "TOPICS") ("class" . "nav-link"))
                                       "Topics")))
                        (right-nav))
                   (%el "main" '( ("id" . "main") ("class" . "home"))
                        (%el "section" '( ("class" . "hero"))
                             (%el "p" '( ("class" . "hero-prompt")) "$ whoami")
                             (%el "h1" '( ("class" . "hero-name")) "Nur Azhar")
                             (%el "p" '( ("class" . "hero-sub"))
                             "IAM, PAM, access-boundary and Non-Human Identity (NHI) verification engineering — 100% Common Lisp on SBCL")
                             (%el "p" '( ("class" . "hero-focus"))
                                  "security-tools (IAM/PAM/NHI analyzers) + pdpa-sg (PDPA Singapore checks) · one monolithic repository")
                             (%el "p" '( ("class" . "hero-bio"))
                                  "Deterministic identity code in Common Lisp on SBCL: privileged-access and boundary verification, machine and agent credential audits, and PDPA Singapore data-boundary checks. Built on CyberArk PAM, Microsoft Entra ID and Active Directory operational experience — safe and vault access, recorded-session review, privileged recertification, MFA and directory access administration. Every command ships with its CLI entry, help text, report catalog and sample from a single registry; no third-party Lisp dependencies.")
                             (%el "div" '( ("class" . "badges"))
                                  (mapcar (lambda (badge)
                                            (%el "span" '( ("class" . "badge")) badge))
                                          +hero-badges+))
                             (%el "p" '( ("class" . "hero-note"))
                                  "career@nurazhar.com · UTC+8 (Singapore) · remote / asynchronous / EOR / B2B")
                             (%el "div" '( ("class" . "hero-cta"))
                                  (%el "a" '( ("class" . "cta-primary")
                                              ("href" . "https://github.com/nurazhardotcom/security-tools")
                                              ("target" . "_blank")
                                              ("rel" . "noopener noreferrer"))
                                       "security-tools — Common Lisp + SBCL"
                                       (%el "span" '( ("class" . "cta-arrow")) "→"))
                                  (%el "a" '( ("class" . "cta-secondary")
                                              ("href" . "mailto:career@nurazhar.com?subject=IAM%20%2F%20PAM%20%2F%20NHI%20inquiry"))
                                       "career@nurazhar.com"
                                       (%el "span" '( ("class" . "cta-arrow")) "→"))
                                  (%el "a" '( ("class" . "cta-secondary") ("href" . "archive"))
                                       "Writing archive"
                                       (%el "span" '( ("class" . "cta-arrow")) "→"))))
                        (%el "section" '( ("class" . "home-section"))
                             (%el "h2" '( ("class" . "section-title"))
                                  "Core Capabilities")
                             (%el "p" '( ("class" . "section-lede"))
                            "Three verification surfaces, one codebase and one toolchain: Common Lisp on SBCL, deterministic output, no ambient authority.")
                             (%el "div" '( ("class" . "focus-grid"))
                                  (mapcar (lambda (card)
                                            (%el "article" '( ("class" . "focus-card"))
                                                 (%el "span" '( ("class" . "card-index"))
                                                      (cdr (assoc "n" card :test #'string=)))
                                                 (%el "h3" '( ("class" . "focus-card-title"))
                                                      (cdr (assoc "title" card :test #'string=)))
                                                 (%el "p" '( ("class" . "expertise-meta"))
                                                      (cdr (assoc "meta" card :test #'string=)))
                                                 (%el "p" '( ("class" . "focus-card-body"))
                                                      (cdr (assoc "body" card :test #'string=)))))
                                          +capability-areas+)))
                        (%el "section" '( ("class" . "home-section"))
                             (%el "h2" '( ("class" . "section-title"))
                                  "Repositories & Archive")
                             (%el "p" '( ("class" . "section-lede"))
                                  "Two repositories, one monolith and one compliance engine; the post archive covers "
                                  (length posts)
                                  " notes.")
                             (%el "div" '( ("class" . "project-grid"))
                                  (mapcar (lambda (project)
                                            (%el "a" (list (cons "href" (cdr (assoc "url" project :test #'string=)))
                                                            '("class" . "project-card")
                                                            '("target" . "_blank")
                                                            '("rel" . "noopener noreferrer"))
                                                 (%el "span" '( ("class" . "project-name"))
                                                      (cdr (assoc "name" project :test #'string=)))
                                                 (%el "p" '( ("class" . "project-desc"))
                                                      (cdr (assoc "desc" project :test #'string=)))
                                                 (%el "p" '( ("class" . "project-outcome"))
                                                      (cdr (assoc "outcome" project :test #'string=)))
                                                 (%el "span" '( ("class" . "project-link"))
                                                      "github ↗")))
                                          +repositories+))
                             (%el "div" '( ("class" . "contact-links"))
                                  (%el "a" '( ("href" . "archive") ("class" . "contact-social"))
                                       "archive")
                                  (%el "a" '( ("href" . "TOPICS") ("class" . "contact-social"))
                                       "TOPICS")))
                        (%el "section" '( ("class" . "home-section contact"))
                             (%el "h2" '( ("class" . "section-title"))
                                  "Engagement")
                             (%el "p" '( ("class" . "contact-lede"))
                                  "Remote-first, asynchronous work: as an EOR engagement, or as a B2B contract through Nusantara LLC (New Mexico). Scope is IAM, PAM, access-boundary and NHI verification engineering, deterministic credential and privilege audits, and PDPA Singapore data-boundary checks — Common Lisp on SBCL throughout.")
                             (%el "div" '( ("class" . "contact-links"))
                                  (%el "a" '( ("href" . "mailto:career@nurazhar.com")
                                              ("class" . "contact-email"))
                                       "career@nurazhar.com")
                                  (%el "a" '( ("href" . "https://github.com/nurazhardotcom")
                                              ("class" . "contact-social")
                                              ("target" . "_blank")
                                              ("rel" . "noopener noreferrer"))
                                       "GitHub")
                                  (%el "a" '( ("href" . "https://www.linkedin.com/in/nur-azhar")
                                              ("class" . "contact-social")
                                              ("target" . "_blank")
                                              ("rel" . "noopener noreferrer"))
                                       "LinkedIn"))))
                   (%el "footer" '( ("class" . "site-footer"))
                        (%el "p" nil "© 2026 nurazhar.com"))
                   (%el "script" nil +theme-toggle-script+))))))

;;; ── Archive page ─────────────────────────────────────────────────────────

(defun render-archive-html (posts)
  "Render the full blog archive (all posts, newest first)."
  (let* ((title "Archive — nurazhar.com")
         (description "Full archive of every post on nurazhar.com.")
         (url (cat *base-url* "/archive"))
         (json-ld-data (list (cons "@context" "https://schema.org")
                             (cons "@type" "CollectionPage")
                             (cons "name" title)
                             (cons "description" description)
                             (cons "url" url))))
    (cat +doctype+
         (%el "html" '( ("lang" . "en"))
              (common-head title description url)
              (%el "body" nil
                   ;; JSON-LD sits in the body so the document stays valid.
                   (json-ld-script json-ld-data)
                   (%el "nav" '( ("class" . "nav"))
                        (%el "div" '( ("class" . "nav-left"))
                             (%el "a" '( ("href" . "/") ("class" . "brand-link"))
                                  "nurazhar"))
                        (right-nav))
                   (%el "main" '( ("id" . "main") ("class" . "post-list archive-list"))
                        (%el "h2" '( ("class" . "archive-header"))
                             "Archive — " (length posts) " posts")
                        (mapcar (lambda (item)
                                  (%el "a" (list (cons "href" (post-slug item))
                                                  '("class" . "post-card"))
                                       (%el "h3" '( ("class" . "post-card-title"))
                                            (post-title item))
                                       (when (post-description item)
                                         (%el "p" '( ("class" . "post-card-description"))
                                              (post-description item)))))
                                posts))
                   (%el "footer" '( ("class" . "site-footer"))
                        (%el "p" nil "© 2026 nurazhar.com"))
                   (%el "script" nil +theme-toggle-script+))))))

;;; ── Agentic AI Security page ─────────────────────────────────────────────

(defparameter +agentic-chain+
  '((("n" . "01")
     ("title" . "Untrusted ingress")
     ("body" . "Web pages, documents, email, tickets, and API payloads can carry instructions that were never meant to control the agent."))
    (("n" . "02")
     ("title" . "Context assembly")
     ("body" . "Retrieval and prompt construction can blur the boundary between data to analyze and instructions to follow."))
    (("n" . "03")
     ("title" . "Tool selection")
     ("body" . "A model may map hostile text to a legitimate function unless identity, scope, and parameters are checked outside the model."))
    (("n" . "04")
     ("title" . "Runtime action")
     ("body" . "Files, databases, network calls, and code execution need explicit authorization, isolation, and observable failure paths."))))

(defparameter +agentic-controls+
  '((("title" . "Context boundaries")
     ("body" . "Treat retrieved content as untrusted data. Preserve provenance, separate instructions from evidence, and make injection attempts visible to operators."))
    (("title" . "Tool integrity")
     ("body" . "Pin tool schemas, validate arguments against strict contracts, and review changes to tool descriptions as part of the software supply chain."))
    (("title" . "Identity and scope")
     ("body" . "Bind each invocation to a human or service identity, a target audience, and the smallest useful action. Do not rely on ambient authority."))
    (("title" . "Contained execution")
     ("body" . "Run risky work in isolated runtimes with default-deny egress, scrubbed environment variables, and a clear audit trail for every side effect."))))

(defparameter +agentic-research+
  '((("title" . "Tool calling, explained")
     ("slug" . "tool-calling-explained")
     ("body" . "Why natural-language output becomes operational control once an agent can invoke functions."))
    (("title" . "Cognitive asymmetry")
     ("slug" . "cognitive-asymmetry-epistemic-bandwidth")
     ("body" . "The divide in the agent era is epistemic bandwidth — building abstractions and querying reasoning engines, not hardware access."))
    (("title" . "Building an AI butler")
     ("slug" . "building-an-ai-butler")
     ("body" . "A systems view of agent architecture, delegation, and the boundaries that keep autonomy useful."))
    (("title" . "The agent-friendly site")
     ("slug" . "making-nurazhar-com-llm-friendly")
     ("body" . "How to publish technical context that humans and AI systems can inspect without guesswork."))))

(defun %agentic-row (label strength)
  "One working-scope row in the agentic hero aside."
  (%el "div" '( ("class" . "agentic-signal-row"))
       (%el "span" nil label)
       (%el "strong" nil strength)))

(defun render-agentic-ai-security-html ()
  "Render the standalone Agentic AI Security research and architecture page."
  (let* ((title "Agentic AI Security | Nur Azhar")
         (description "Security architecture for agentic AI systems: indirect prompt injection, RAG trust boundaries, MCP tool integrity, identity scope, and contained execution.")
         (url (cat *base-url* "/agentic-ai-security"))
         (json-ld-data (list (cons "@context" "https://schema.org")
                             (cons "@type" "WebPage")
                             (cons "name" title)
                             (cons "description" description)
                             (cons "url" url)
                             (cons "about" (list "Agentic AI security"
                                                 "Indirect prompt injection"
                                                 "MCP security"
                                                 "Tool authorization"
                                                 "Runtime sandboxing")))))
    (cat +doctype+
         (%el "html" '( ("lang" . "en"))
              (common-head title description url)
              (%el "body" nil
                   (json-ld-script json-ld-data)
                   (%el "nav" '( ("class" . "nav"))
                        (%el "div" '( ("class" . "nav-left"))
                             (%el "a" '( ("href" . "/") ("class" . "brand-link"))
                                  "nurazhar")
                             (%el "div" '( ("class" . "nav-links"))
                                  (%el "a" '( ("href" . "archive") ("class" . "nav-link"))
                                       "Archive")
                                  (%el "a" '( ("href" . "agentic-ai-security")
                                              ("class" . "nav-link")
                                              ("aria-current" . "page"))
                                       "Agentic AI Security")
                                  (%el "a" '( ("href" . "hire") ("class" . "nav-link"))
                                       "Hire me")))
                        (right-nav))
                   (%el "main" '( ("id" . "main") ("class" . "agentic-page"))
                        (%el "section" '( ("class" . "agentic-hero"))
                             (%el "div" '( ("class" . "agentic-hero-copy"))
                                  (%el "p" '( ("class" . "agentic-eyebrow"))
                                       "Agentic AI security")
                                  (%el "h1" '( ("class" . "agentic-title"))
                                       "Make the tool boundary explicit.")
                                  (%el "p" '( ("class" . "agentic-lede"))
                                       "Security architecture for systems where untrusted data can influence model context, tool selection, and runtime execution.")
                                  (%el "div" '( ("class" . "agentic-actions"))
                                       (%el "a" '( ("href" . "#approach")
                                                   ("class" . "agentic-primary"))
                                            "Read the approach")
                                       (%el "a" '( ("href" . "archive")
                                                   ("class" . "agentic-secondary"))
                                            "View research")))
                             (%el "aside" '( ("class" . "agentic-signal"))
                                  (%el "p" '( ("class" . "agentic-signal-label"))
                                       "Working scope")
                                  (%agentic-row "Context" "untrusted")
                                  (%agentic-row "Tools" "scoped")
                                  (%agentic-row "Runtime" "contained")
                                  (%agentic-row "Evidence" "auditable")))
                        (%el "section" '( ("id" . "approach") ("class" . "agentic-section"))
                             (%el "h2" '( ("class" . "agentic-section-title"))
                                  "The risk is a chain")
                             (%el "p" '( ("class" . "agentic-section-intro"))
                                  "Agentic failures rarely begin with one dramatic prompt. They emerge when untrusted content crosses several boundaries without an independent check.")
                             (%el "div" '( ("class" . "agentic-chain"))
                                  (mapcar (lambda (step)
                                            (%el "article" '( ("class" . "agentic-chain-step"))
                                                 (%el "span" '( ("class" . "agentic-step-number"))
                                                      (cdr (assoc "n" step :test #'string=)))
                                                 (%el "h3" nil
                                                      (cdr (assoc "title" step :test #'string=)))
                                                 (%el "p" nil
                                                      (cdr (assoc "body" step :test #'string=)))))
                                          +agentic-chain+)))
                        (%el "section" '( ("class" . "agentic-section agentic-section-tinted"))
                             (%el "h2" '( ("class" . "agentic-section-title"))
                                  "Four controls outside the model")
                             (%el "div" '( ("class" . "agentic-control-grid"))
                                  (mapcar (lambda (control)
                                            (%el "article" '( ("class" . "agentic-control"))
                                                 (%el "h3" nil
                                                      (cdr (assoc "title" control :test #'string=)))
                                                 (%el "p" nil
                                                      (cdr (assoc "body" control :test #'string=)))))
                                          +agentic-controls+))
                             (%el "div" '( ("class" . "card")
                                           ("style" . "margin-top:24px;border-left:4px solid var(--color-accent, #38bdf8);padding:20px;background:var(--color-surface-2, #111c2e);border-radius:12px;"))
                                  (%el "h3" '( ("style" . "margin:0 0 10px;font-size:1.1rem;color:var(--color-accent, #38bdf8);"))
                                       "🏛️ Enterprise Governance & Infrastructure Alignment")
                                  (%el "p" '( ("style" . "margin:0 0 12px;font-size:0.95rem;color:var(--color-text-secondary, #cbd5e1);"))
                                       "In enterprise banking and government enclaves, agentic automation must adhere to existing Zero-Trust controls:")
                                  (%el "ul" '( ("style" . "margin:0;padding-left:20px;font-size:0.95rem;color:var(--color-text-secondary, #cbd5e1);line-height:1.6;"))
                                       (%el "li" '( ("style" . "margin-bottom:8px;"))
                                            (%el "b" nil "Identity & Privilege:")
                                            " Agentic tool calls must pull dynamic, time-bound credentials from PAM vaults (e.g., CyberArk CCP) rather than storing standing keys.")
                                       (%el "li" '( ("style" . "margin-bottom:8px;"))
                                            (%el "b" nil "Egress & Segmentation:")
                                            " Agent runtimes execute inside microsegmented VLANs behind Default-Deny firewalls with strict SNAT egress limits.")
                                       (%el "li" '( ("style" . "margin-bottom:0;"))
                                            (%el "b" nil "Human-in-the-Loop Audit Trails:")
                                            " High-impact actions (patching, privilege escalation, risk acceptances) require deterministic ServiceNow approval gates before execution."))))
                        (%el "section" '( ("class" . "agentic-section"))
                             (%el "h2" '( ("class" . "agentic-section-title"))
                                  "A practical assessment surface")
                             (%el "div" '( ("class" . "agentic-matrix"))
                                  (%el "div" '( ("class" . "agentic-matrix-row"))
                                       (%el "h3" nil "Ingress and retrieval")
                                       (%el "p" nil "Trace web, email, document, and API inputs into RAG stores and prompt assembly. Record provenance and test poisoned or instruction-shaped content."))
                                  (%el "div" '( ("class" . "agentic-matrix-row"))
                                       (%el "h3" nil "MCP and tool execution")
                                       (%el "p" nil "Review tool descriptions, argument schemas, authorization scopes, token exchange, and the difference between a requested action and an allowed action."))
                                  (%el "div" '( ("class" . "agentic-matrix-row"))
                                       (%el "h3" nil "Edge and application runtime")
                                       (%el "p" nil "Harden request signatures, egress destinations, environment exposure, process identity, and error handling before a model can reach infrastructure."))
                                  (%el "div" '( ("class" . "agentic-matrix-row"))
                                       (%el "h3" nil "Evaluation and evidence")
                                       (%el "p" nil "Turn adversarial prompts and tool misuse cases into repeatable tests. Keep findings close to code, configuration, and the boundary they exercise."))))
                        (%el "section" '( ("class" . "agentic-section agentic-delivery"))
                             (%el "div" '( ("class" . "agentic-delivery-copy"))
                                  (%el "h2" '( ("class" . "agentic-section-title"))
                                       "What the research produces")
                                  (%el "p" '( ("class" . "agentic-section-intro"))
                                       "The output is a source-backed research package, not a fear document."))
                             (%el "ul" '( ("class" . "agentic-delivery-list"))
                                  (%el "li" nil "Trust-boundary maps and threat models")
                                  (%el "li" nil "Tool schema and authorization reviews")
                                  (%el "li" nil "Adversarial test cases with reproducible evidence")
                                  (%el "li" nil "Remediation guidance for application and infrastructure teams")))
                        (%el "section" '( ("class" . "agentic-section agentic-research-section"))
                             (%el "h2" '( ("class" . "agentic-section-title"))
                                  "Research direction")
                             (%el "div" '( ("class" . "agentic-research-grid"))
                                  (mapcar (lambda (item)
                                            (%el "a" (list (cons "href" (cdr (assoc "slug" item :test #'string=)))
                                                            '("class" . "agentic-research-card"))
                                                 (%el "h3" nil (cdr (assoc "title" item :test #'string=)))
                                                 (%el "p" nil (cdr (assoc "body" item :test #'string=)))
                                                 (%el "span" nil "Read the note ↗")))
                                          +agentic-research+)))
                        (%el "section" '( ("class" . "agentic-final"))
                             (%el "p" '( ("class" . "agentic-final-label"))
                                  "Systems security, applied")
                             (%el "h2" nil
                                  "Autonomy is useful only when its boundaries are testable.")
                             (%el "p" nil
                                  "This page is active research and architecture. The methods are published as source-backed research rather than packaged as unverified service promises.")
                             (%el "a" '( ("href" . "mailto:career@nurazhar.com")
                                         ("class" . "agentic-primary"))
                                  "Start a technical conversation")))
                   (%el "footer" '( ("class" . "site-footer"))
                        (%el "p" nil "© 2026 nurazhar.com"))
                   (%el "script" nil +theme-toggle-script+))))))

;;; ── Tag archive page ─────────────────────────────────────────────────────

(defun render-tag-html (tag posts)
  "Render a tag archive page listing all posts with a given tag."
  (let* ((title (cat "Tag: " tag " — nurazhar.com"))
         (description (cat "Posts tagged with \"" tag "\""))
         (url (cat *base-url* "/" (tag-page-path tag)))
         (json-ld-data (list (cons "@context" "https://schema.org")
                             (cons "@type" "CollectionPage")
                             (cons "name" title)
                             (cons "description" description)
                             (cons "url" url))))
    (cat +doctype+
         (%el "html" '( ("lang" . "en"))
              (common-head title description url
                           (when (< (length posts) +min-indexed-tag-posts+)
                             "noindex, follow"))
              (json-ld-script json-ld-data)
              (%el "body" nil
                   (%el "nav" '( ("class" . "nav"))
                        (%el "a" '( ("href" . "/") ("class" . "nav-link"))
                             "← Home")
                        (right-nav))
                   (%el "main" '( ("class" . "post-list"))
                        (%el "h2" '( ("class" . "tag-header"))
                             "Posts tagged: " tag)
                        (mapcar (lambda (item)
                                  (%el "a" (list (cons "href" (post-slug item))
                                                  '("class" . "post-card"))
                                       (%el "h3" '( ("class" . "post-card-title"))
                                            (post-title item))
                                       (when (post-description item)
                                         (%el "p" '( ("class" . "post-card-description"))
                                              (post-description item)))))
                                posts))
                   (%el "footer" '( ("class" . "site-footer"))
                        (%el "p" nil "© 2026 nurazhar.com"))
                   (%el "script" nil +theme-toggle-script+))))))

;;; ── Hire page ───────────────────────────────────────────────────────────
;;; The engagement surface, in the frontpage's own vocabulary: what is sold,
;;; which repositories it ships from, the boundaries, the rail and contact.
;;; No biography, no direction-of-travel copy, no second positioning.

(defparameter +hire-offer+
  '((("n" . "01")
     ("title" . "Privileged access & boundary checks")
     ("body" . "Privileged-account state, recertification evidence and access-boundary invariants, verified deterministically by an SBCL analyzer in security-tools. Fixed scope, 3-5 days."))
    (("n" . "02")
     ("title" . "Non-Human Identity (NHI) audit")
     ("body" . "Token scope and audience, credential lifetime and expiry, rotation state and least-privilege drift across service accounts, automation identities and agents. Fixed scope, 3-7 days."))
    (("n" . "03")
     ("title" . "Identity lifecycle & federation trust")
     ("body" . "Joiner/mover/leaver and role matching, federation-trust and credential proofs, secret and lease hygiene — reproducible CLI output from one command registry. Fixed scope, 3-7 days."))
    (("n" . "04")
     ("title" . "Access review & just-in-time privilege")
     ("body" . "Recertification evidence, JIT privilege windows, dormant-account rules, exception report and repeatable CLI over CSV/API exports. Weekly retainer."))
    (("n" . "05")
     ("title" . "PDPA Singapore data boundaries")
     ("body" . "pdpa-sg gates: NRIC Mod-11 scanning, PII detection and redaction, SARIF/JSON/HTML output, CI enforcement. Fixed-fee pilot."))))

(defun render-hire-html ()
  "Render the engagement page: offer, proof repositories, boundaries, rail,
   contact. Reuses index classes; no new CSS."
  (let* ((title "Hire me — IAM, PAM and NHI Verification in Common Lisp | Nur Azhar")
         (description "IAM, PAM, access-boundary and Non-Human Identity (NHI) verification work in 100% Common Lisp on SBCL: the security-tools analyzers and the pdpa-sg PDPA Singapore checks in one monolithic repository, backed by CyberArk PAM, Microsoft Entra ID and Active Directory operational experience. Remote-first and asynchronous, as an EOR engagement or a B2B contract through Nusantara LLC (New Mexico). Contact: career@nurazhar.com.")
         (url (cat *base-url* "/hire"))
         (contact-cta "mailto:career@nurazhar.com?subject=IAM%20%2F%20PAM%20%2F%20NHI%20engagement%20inquiry")
         (json-ld-data (list (cons "@context" "https://schema.org")
                             (cons "@type" "WebPage")
                             (cons "name" title)
                             (cons "description" description)
                             (cons "url" url)
                             (cons "about" (list "Identity and Access Management"
                               "Privileged Access Management"
                              "Non-Human Identity"
                              "Access Boundaries"
                              "Common Lisp"
                              "SBCL"
                              "PDPA Singapore"
                              "Contract engagement")))))
    (cat +doctype+
         (%el "html" '( ("lang" . "en"))
              (let ((*og-image-alt*
                      "Nur Azhar — IAM, PAM and NHI verification in Common Lisp on SBCL"))
                (common-head title description url))
              (%el "body" nil
                   (json-ld-script json-ld-data)
                   (%el "nav" '( ("class" . "nav"))
                        (%el "div" '( ("class" . "nav-left"))
                             (%el "a" '( ("href" . "/") ("class" . "brand-link"))
                                  "nurazhar")
                             (%el "div" '( ("class" . "nav-links"))
                                  (%el "a" '( ("href" . "archive") ("class" . "nav-link"))
                                       "Archive")
                                  (%el "a" '( ("href" . "hire")
                                              ("class" . "nav-link")
                                              ("aria-current" . "page"))
                                       "Hire me")))
                        (right-nav))
                   (%el "main" '( ("id" . "main") ("class" . "home"))
                        (%el "section" '( ("class" . "hero"))
                             (%el "p" '( ("class" . "hero-prompt")) "$ cat hire.txt")
                             (%el "h1" '( ("class" . "hero-name")) "Hire me")
                             (%el "p" '( ("class" . "hero-sub"))
                                  "IAM, PAM, access-boundary and Non-Human Identity (NHI) verification — 100% Common Lisp on SBCL")
                             (%el "p" '( ("class" . "hero-focus"))
                                  "security-tools (IAM/PAM/NHI analyzers) + pdpa-sg (PDPA Singapore checks) · one monolithic repository")
                             (%el "p" '( ("class" . "hero-bio"))
                                  "Delivered as deterministic identity code in Common Lisp on SBCL: privileged-access and boundary verification, machine and agent credential audits, and PDPA Singapore data-boundary checks. The operational context behind it is CyberArk PAM — safe and vault access, recorded-session review, privileged recertification — with Microsoft Entra ID and Active Directory access administration and MFA. Every command ships with its CLI entry, help text, report catalog and sample from a single registry; no third-party Lisp dependencies.")
                             (%el "div" '( ("class" . "badges"))
                                  (mapcar (lambda (badge)
                                            (%el "span" '( ("class" . "badge")) badge))
                                          +hero-badges+))
                             (%el "p" '( ("class" . "hero-note"))
                                  "career@nurazhar.com · remote-first / asynchronous / EOR / B2B")
                             (%el "div" '( ("class" . "hero-cta"))
                                  (%el "a" (list (cons "class" "cta-primary")
                                                  (cons "href" contact-cta))
                                       "Start an engagement"
                                       (%el "span" '( ("class" . "cta-arrow")) "→"))
                                  (%el "a" '( ("class" . "cta-secondary")
                                              ("href" . "https://github.com/nurazhardotcom/security-tools")
                                              ("target" . "_blank")
                                              ("rel" . "noopener noreferrer"))
                                       "security-tools — Common Lisp + SBCL"
                                       (%el "span" '( ("class" . "cta-arrow")) "→"))))
                        (%el "section" '( ("class" . "home-section"))
                             (%el "h2" '( ("class" . "section-title"))
                                  "Engagement — what is sold, in what scope")
                             (%el "p" '( ("class" . "section-lede"))
                                  "Fixed-scope work; every item is backed by a command in security-tools or pdpa-sg, and hands over code, evidence and a repeatable CLI.")
                             (%el "div" '( ("class" . "focus-grid"))
                                  (mapcar (lambda (card)
                                            (%el "article" '( ("class" . "focus-card"))
                                                 (%el "span" '( ("class" . "card-index"))
                                                      (cdr (assoc "n" card :test #'string=)))
                                                 (%el "h3" '( ("class" . "focus-card-title"))
                                                      (cdr (assoc "title" card :test #'string=)))
                                                 (%el "p" '( ("class" . "focus-card-body"))
                                                      (cdr (assoc "body" card :test #'string=)))))
                                          +hire-offer+)))
                        (%el "section" '( ("class" . "home-section"))
                             (%el "h2" '( ("class" . "section-title"))
                                  "Proof — the repositories the work ships from")
                             (%el "p" '( ("class" . "section-lede"))
                             "Two repositories: one monolith of IAM/PAM/NHI analyzers, one PDPA Singapore compliance engine. Check the build command on each; nothing here is a slide.")
                             (%el "div" '( ("class" . "project-grid"))
                                  (mapcar (lambda (project)
                                            (%el "a" (list (cons "href" (cdr (assoc "url" project :test #'string=)))
                                                            '("class" . "project-card")
                                                            '("target" . "_blank")
                                                            '("rel" . "noopener noreferrer"))
                                                 (%el "span" '( ("class" . "project-name"))
                                                      (cdr (assoc "name" project :test #'string=)))
                                                 (%el "p" '( ("class" . "project-desc"))
                                                      (cdr (assoc "desc" project :test #'string=)))
                                                 (%el "p" '( ("class" . "project-outcome"))
                                                      (cdr (assoc "outcome" project :test #'string=)))
                                                 (%el "span" '( ("class" . "project-link"))
                                                      "github ↗")))
                                          +repositories+)))
                        (%el "section" '( ("class" . "home-section"))
                             (%el "h2" '( ("class" . "section-title")) "Scope boundaries")
                             (%el "p" '( ("class" . "contact-lede"))
                                  "Sold: deterministic verification of privilege, access boundaries and machine credentials, and PDPA Singapore data-boundary checks — implemented, tested and reviewed in Common Lisp on SBCL.")
                             (%el "p" '( ("class" . "contact-lede"))
                                  "Not sold: greenfield CyberArk component deployment (CPM, PSM, PVWA), Conjur in production, Vault HA/DR, or a directory and federation migration not personally executed. Adjacent work that is sold: operations, controls, evidence, reviews, scripting and remediation.")
                             (%el "p" '( ("class" . "contact-lede"))
                                  "Scope is fixed in a signed one-pager before work begins."))
                        (%el "section" '( ("class" . "home-section contact"))
                             (%el "h2" '( ("class" . "section-title")) "Engagement rail")
                             (%el "p" '( ("class" . "contact-lede"))
                                  "Remote-first and asynchronous: either an EOR engagement, or a B2B contract through Nusantara LLC (New Mexico).")
                             (%el "p" '( ("class" . "contact-lede"))
                                  "A fixed-scope trial is available — two weeks, 50% deposit to start and 50% on delivery; code, documentation and pipeline configuration stay with you. Fee, currency, payment cycle, data residency and permitted work location are fixed in the signed one-pager.")
                             (%el "p" '( ("class" . "contact-lede"))
                                  "Routing is by email: send the scope and the systems involved to career@nurazhar.com.")
                             (%el "div" '( ("class" . "contact-links"))
                                  (%el "a" (list (cons "href" contact-cta)
                                                  '("class" . "contact-email"))
                                       "career@nurazhar.com")
                                  (%el "a" '( ("href" . "https://github.com/nurazhardotcom")
                                              ("class" . "contact-social")
                                              ("target" . "_blank")
                                              ("rel" . "noopener noreferrer"))
                                       "GitHub")
                                  (%el "a" '( ("href" . "https://www.linkedin.com/in/nur-azhar")
                                              ("class" . "contact-social")
                                              ("target" . "_blank")
                                              ("rel" . "noopener noreferrer"))
                                       "LinkedIn"))))
                   (%el "footer" '( ("class" . "site-footer"))
                        (%el "p" nil "© 2026 nurazhar.com"))
                   (%el "script" nil +theme-toggle-script+))))))


;;; ── 404 page ─────────────────────────────────────────────────────────────

(defun render-404-html ()
  "Branded 404. Pages serves docs/404.html with a 404 status for unknown
   paths; without it, missing URLs soft-404 (200 + wrong body), which search
   engines report as crawled-not-indexed instead of honest 404s. Noindex: a
   404 must never enter the index under any URL."
  (let* ((title "Page not found — nurazhar.com")
         (description "That URL does not exist on nurazhar.com.")
         (url (cat *base-url* "/404")))
    (cat +doctype+
         (%el "html" '( ("lang" . "en"))
              (common-head title description url "noindex, follow")
              (%el "body" nil
                   (%el "nav" '( ("class" . "nav"))
                        (%el "div" '( ("class" . "nav-left"))
                             (%el "a" '( ("href" . "/") ("class" . "brand-link"))
                                  "nurazhar")
                             (%el "div" '( ("class" . "nav-links"))
                                  (%el "a" '( ("href" . "archive") ("class" . "nav-link"))
                                       "Archive")
                                  (%el "a" '( ("href" . "hire") ("class" . "nav-link"))
                                       "Hire me")))
                        (right-nav))
                   (%el "main" '( ("id" . "main") ("class" . "post"))
                        (%el "header" '( ("class" . "post-header"))
                             (%el "h1" '( ("class" . "post-title"))
                                  "404 — nothing here")
                             (%el "p" nil
                                  "That URL never existed, or the post was unpublished. Try the archive or the homepage."))
                        (%el "p" nil
                             (%el "a" '( ("href" . "/")) "← Home")
                             " · "
                             (%el "a" '( ("href" . "archive")) "Archive")))
                   (%el "footer" '( ("class" . "site-footer"))
                        (%el "p" nil "© 2026 nurazhar.com"))
                   (%el "script" nil +theme-toggle-script+))))))
