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
         (built-at (iso-timestamp)))
    (write-text (repo-file (cat *out-dir* "/build.json"))
                (cat "{\"commit\":\"" rev "\",\"dirty\":"
                     (if dirty "true" "false")
                     ",\"built_at\":\"" built-at "\"}"))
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
                  '("content" . "Nur Azhar — Systems Engineer, Platform/DevSecOps Track"))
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

;;; ── Index page (portfolio landing) ───────────────────────────────────────

(defparameter +hero-badges+
  '("Singapore Citizen · Available Immediately"
    "Remote APAC / Global Contract · UTC+8 with EMEA Overlap"
    "SG Hybrid Contracts Considered"))

(defparameter +expertise-areas+
  '((("n" . "01")
     ("title" . "Privileged Access Operations")
     ("meta" . "CyberArk safes/vault · session review · recertification · RSA SecurID")
     ("body" . "Privileged access run as operations: CyberArk safe/vault access, recorded-session review and periodic privileged-access recertification in regulated government environments, RSA SecurID MFA, monthly privilege reviews and weekly 90-day inactive-account reviews across provisioning, recertification and deprovisioning workflows."))
    (("n" . "02")
     ("title" . "Access Governance & Automation")
     ("meta" . "JML controls · RBAC least-privilege · audit evidence · Python/Babashka")
     ("body" . "Joiner-mover-leaver controls, RBAC with least privilege, and deterministic audit evidence. Python and Babashka automation for access audits, dormant-account rules, MFA-gap reports and CI policy gates — operations first, automation where it removes manual review effort."))
    (("n" . "03")
     ("title" . "SecOps & Vulnerability Operations")
     ("meta" . "Carbon Black · SOC advisories · Tenable scans · VAPT closure")
     ("body" . "24/7 security operations: Carbon Black EDR triage, HTSOC/GCSOC/IOC advisory handling with SLA evidence, Tenable credentialed scans with target onboarding and audit reviews, IBM Guardium administration, and 125 VAPT findings across 29 systems driven to validated closure."))))

(defparameter +focus-areas+
  '((("n" . "01")
     ("title" . "PAM Operations")
     ("body" . "CyberArk safe/vault access, recorded-session review, privileged-access recertification, RSA SecurID, and AD access administration — reliable operations with audit-ready evidence."))
    (("n" . "02")
     ("title" . "Access Governance + Automation")
     ("body" . "Joiner/mover/leaver evidence, dormant-account and MFA-gap detection, OPA/Rego least-privilege gates in CI/CD. Deterministic CLI tooling (pam-audit, identity-policy-as-code) that cuts audit prep from weeks to hours."))
    (("n" . "03")
     ("title" . "SecOps & Vulnerability Operations")
     ("body" . "EDR triage, SOC advisory handling, Tenable credentialed scanning, Guardium administration, and VAPT remediation tracking to validated closure — the second lane behind IAM/PAM."))))

(defparameter +featured-projects+
  '((("name" . "pam-audit")
     ("desc" . "PAM / SCIM audit CLI — detects dormant accounts, missing MFA and unvaulted privilege; exports deterministic audit evidence. Portfolio lab — not a production CyberArk integration.")
     ("outcome" . "Outcome: evidence-ready access reviews that cut audit prep from weeks to hours.")
     ("url" . "https://github.com/nurazhardotcom/pam-audit"))
    (("name" . "identity-policy-as-code")
     ("desc" . "Identity policy-as-code — OPA/Rego deny rules evaluate Terraform/OpenTofu plans before deployment.")
     ("outcome" . "Outcome: least-privilege enforced pre-deploy; blocks risky IAM before it ships.")
     ("url" . "https://github.com/nurazhardotcom/identity-policy-as-code"))
    (("name" . "pdpa-sg")
     ("desc" . "Singapore PDPA compliance-as-code toolkit — NRIC Mod-11 static scanning, PII redaction, SARIF/JSON/HTML output, CI gate.")
     ("outcome" . "Outcome: PDPA-safe pipelines that pass regulatory review. Audits every post on this site.")
     ("url" . "https://github.com/nurazhardotcom/pdpa-sg"))
    (("name" . "identity-control-plane")
     ("desc" . "Workload identity control plane — enforcement API with fail-closed OPA authorization. Portfolio lab.")
     ("outcome" . "Outcome: repeatable access-decision evidence with no ambient authority.")
     ("url" . "https://github.com/nurazhardotcom/identity-control-plane"))))

(defparameter +curated-posts+
  '("dogfooding-flight-recorder-caught-four-bugs"
    "immutable-agent-state-three-storage-layers"
    "pdpa-sg-clj-architecture"
    "security-automation-tools-babashka-monorepo"
    "making-nurazhar-com-llm-friendly"))

;;; Editorial display titles for the homepage cards. The linked posts keep
;;; their own frontmatter titles; these overrides affect the landing page only.
(defparameter +curated-title-overrides+
  '(("immutable-agent-state-three-storage-layers"
     . "Architectural Patterns: Multi-Tiered State Storage for Immutable Systems")))

(defun %faq-entity (question answer)
  "One FAQPage mainEntity entry."
  (list (cons "@type" "Question")
        (cons "name" question)
        (cons "acceptedAnswer"
              (list (cons "@type" "Answer") (cons "text" answer)))))

(defun render-index-html (posts)
  "Render the portfolio landing page: hero, focus areas, projects, curated
   research, and contact. The full archive lives on /archive."
  (let* ((title "Nur Azhar — Systems Engineer, Platform/DevSecOps Track")
         (description "Systems engineer retraining toward platform/DevSecOps — Kubernetes, Terraform/OpenTofu, CI/CD and OPA — on a CyberArk PAM / IAM operations background: vault operations, session review, recertification, RSA MFA, AD administration, Tenable scans and SecOps to closure. Singapore citizen, available immediately for remote APAC/global contract, SG hybrid considered.")
         (url (cat *base-url* "/"))
         (curated (loop for slug in +curated-posts+
                        for found = (find slug posts :key #'post-slug :test #'string=)
                        when found
                          collect (let ((override (cdr (assoc slug +curated-title-overrides+
                                                              :test #'string=))))
                                    (if override
                                        (let ((copy (copy-post found)))
                                          (setf (post-title copy) override)
                                          copy)
                                        found))))
         (json-ld-data
           (list
            (list (cons "@context" "https://schema.org")
                  (cons "@type" "Person")
                  (cons "name" "Nur Azhar")
                  (cons "jobTitle" "Systems Engineer — Platform/DevSecOps Track")
                  (cons "description" description)
                  (cons "url" url)
                  (cons "sameAs" (list "https://github.com/nurazhardotcom"
                                        "https://www.linkedin.com/in/nur-azhar"))
                  (cons "knowsAbout"
                        (list "PAM" "CyberArk" "Access Governance" "Active Directory"
                              "RSA SecurID" "IBM Guardium" "Tenable" "Carbon Black"
                              "Vulnerability Management" "OPA" "Rego" "Python"
                              "PowerShell" "Bash" "REST APIs" "CI/CD" "Kubernetes"
                              "Terraform/OpenTofu")))
            (list (cons "@context" "https://schema.org")
                  (cons "@type" "Blog")
                  (cons "name" "Nur Azhar — Systems Engineer, Platform/DevSecOps Track")
                  (cons "description" description)
                  (cons "url" url))
            (list (cons "@context" "https://schema.org")
                  (cons "@type" "FAQPage")
                  (cons "mainEntity"
                        (list
                         (%faq-entity
                          "What is Nur Azhar's technical focus?"
                          "Systems engineer retraining toward platform/DevSecOps — Kubernetes, Terraform/OpenTofu, CI/CD and OPA — on a CyberArk PAM and IAM operations background: safe/vault operations, recorded-session review, access recertification, RSA MFA, AD access administration, Tenable credentialed scanning and 24/7 security operations in regulated environments.")
                         (%faq-entity
                          "Which CyberArk components were owned in production?"
                          "Production ownership was operations — safe/vault access, session review and recertification — not greenfield Vault/DR deployment.")
                         (%faq-entity
                          "What is the enterprise hands-on background?"
                          "Hands-on across CyberArk PAM operations, RSA SecurID 2FA with monthly privilege and weekly 90-day recertification, Active Directory and M365 access administration, IBM Guardium administration, Tenable Nessus scans, Carbon Black EDR triage, and delivery of CSA CyberTrust Mark remediation with 125 VAPT findings to validated closure. ")
                         (%faq-entity
                          "How do I start a hiring conversation?"
                           "Email career@nurazhar.com about platform/DevSecOps, PAM/IAM operations or SecOps contracts, or see sprint terms at https://nurazhar.com/hire. Singapore citizen, available immediately, remote APAC/global contract with UTC+8 and EMEA overlap; Singapore hybrid considered.")))))))
    (cat +doctype+
         (%el "html" '( ("lang" . "en"))
              (common-head title description url)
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
                                  (%el "a" '( ("href" . "hire") ("class" . "nav-link"))
                                       "Hire me")))
                        (right-nav))
                   (%el "main" '( ("id" . "main") ("class" . "home"))
                        (%el "section" '( ("class" . "hero"))
                             (%el "p" '( ("class" . "hero-prompt")) "$ whoami")
                             (%el "h1" '( ("class" . "hero-name")) "Nur Azhar")
                             (%el "p" '( ("class" . "hero-sub"))
                                  "Systems engineer retraining toward platform / DevSecOps")
                             (%el "p" '( ("class" . "hero-focus"))
                                  "Kubernetes — Terraform/OpenTofu — CI/CD — OPA · IAM/PAM operations background")
                             (%el "p" '( ("class" . "hero-bio"))
                                   "CyberArk PAM and IAM Operations Engineer with 8 years across regulated government, critical-infrastructure and enterprise environments. Safe/vault operations, session review, access recertification, RSA MFA, Active Directory, Tenable credentialed scanning and 24/7 security operations to closure — including 125 VAPT findings to validated closure. Builds Python and Babashka automation for access audits and policy gates. Available immediately from Singapore for remote APAC/global contracts or Singapore hybrid engagements. Production ownership was operations, not greenfield deployment. Now retraining toward platform engineering — Kubernetes, Terraform/OpenTofu, CI/CD and policy gates.")
                             (%el "div" '( ("class" . "badges"))
                                  (mapcar (lambda (badge)
                                            (%el "span" '( ("class" . "badge")) badge))
                                          +hero-badges+))
                             (%el "p" '( ("class" . "hero-note"))
                                  "Singapore Citizen · Available Immediately · Remote APAC/Global · UTC+8 with EMEA Overlap")
                             (%el "div" '( ("class" . "hero-cta"))
                                  (%el "a" '( ("class" . "cta-primary")
                                              ("href" . "https://github.com/nurazhardotcom")
                                              ("target" . "_blank")
                                              ("rel" . "noopener noreferrer"))
                                       "View Open-Source Security Automation Repositories"
                                       (%el "span" '( ("class" . "cta-arrow")) "→"))
                                  (%el "a" '( ("class" . "cta-secondary")
                                              ("href" . "mailto:career@nurazhar.com?subject=Platform%20%2F%20DevSecOps%20Role%20—%20Inquiry"))
                                       "Contact for Platform / DevSecOps Roles"
                                       (%el "span" '( ("class" . "cta-arrow")) "→"))
                                  (%el "a" '( ("class" . "cta-secondary") ("href" . "hire"))
                                       "Fixed-scope paid trial — see terms"
                                       (%el "span" '( ("class" . "cta-arrow")) "→"))))
                        (%el "section" '( ("class" . "home-section"))
                             (%el "h2" '( ("class" . "section-title"))
                                  "Hiring Lanes — Operations Background, Platform Direction")
                             (%el "div" '( ("class" . "focus-grid"))
                                  (mapcar (lambda (card)
                                            (%el "article" '( ("class" . "focus-card"))
                                                 (%el "span" '( ("class" . "card-index"))
                                                      (cdr (assoc "n" card :test #'string=)))
                                                 (%el "h3" '( ("class" . "focus-card-title"))
                                                      (cdr (assoc "title" card :test #'string=)))
                                                 (%el "p" '( ("class" . "focus-card-body"))
                                                      (cdr (assoc "body" card :test #'string=)))))
                                          +focus-areas+)))
                        (%el "section" '( ("class" . "home-section"))
                             (%el "h2" '( ("class" . "section-title"))
                                  "Operations Evidence, Not Architecture Slides")
                             (%el "p" '( ("class" . "section-lede"))
                                  "Three hiring lanes, one operating principle: reliable operations, audit-ready evidence, and automation where it removes manual review effort. Direction of travel: platform engineering — Kubernetes, Terraform/OpenTofu, CI/CD.")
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
                                          +expertise-areas+)))
                        (%el "section" '( ("class" . "home-section"))
                             (%el "h2" '( ("class" . "section-title"))
                                  "Availability — Contract Sprints")
                             (%el "p" '( ("class" . "section-lede"))
                                  "Available immediately from Singapore for remote APAC/global contracts (UTC+8 with EMEA overlap); Singapore hybrid considered. Adjacent billable work I already do: privileged-access review sprints, IAM runbook packs, VAPT closure tracking, access-review automation, PDPA pre-commit gates.")
                             (%el "a" '( ("href" . "hire") ("class" . "agentic-promo-link"))
                                  "See sprint terms"))
                        (%el "section" '( ("class" . "home-section"))
                             (%el "h2" '( ("class" . "section-title"))
                                  "Proof — PAM Audit, Policy Gates, PDPA Scanner")
                             (%el "p" '( ("class" . "section-lede"))
                                  "Auditable, deterministic access-review and policy tooling. Portfolio labs — not production CyberArk integrations — with tests and CI badges on main.")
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
                                          +featured-projects+)))
                        (%el "section" '( ("class" . "home-section"))
                             (%el "h2" '( ("class" . "section-title"))
                                  "Research & Writing")
                             (%el "p" '( ("class" . "section-lede"))
                                  "Selected deep-dives on operations, platform retraining, and vulnerability closure. Full archive of "
                                  (length posts)
                                  " posts on "
                                  (%el "a" '( ("href" . "archive")) "the archive page."))
                             (%el "div" '( ("class" . "post-list home-posts"))
                                  (mapcar (lambda (item)
                                            (%el "a" (list (cons "href" (post-slug item))
                                                            '("class" . "post-card"))
                                                 (%el "h3" '( ("class" . "post-card-title"))
                                                      (post-title item))
                                                 (when (post-description item)
                                                   (%el "p" '( ("class" . "post-card-description"))
                                                        (post-description item)))))
                                          curated)))
                        (%el "section" '( ("class" . "home-section contact"))
                             (%el "h2" '( ("class" . "section-title"))
                                  "Open Source & Platform / Operations Contracts")
                             (%el "p" '( ("class" . "contact-lede"))
                                  "Explore the proof repos, or reach out about platform/DevSecOps, PAM/IAM operations, or SecOps contracts — remote APAC/global or Singapore hybrid. Singapore citizen, available immediately. Direct contact:")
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
                                       "LinkedIn")
                                  (%el "a" '( ("href" . "hire") ("class" . "contact-social"))
                                       "Trial terms"))))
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

;;; ── Hire page ────────────────────────────────────────────────────────────
;;; Conversion surface: offer + proof repos + paid-trial terms + contact.
;;; Reuses index classes; no new CSS.

(defparameter +hire-offer+
  '((("n" . "01")
     ("title" . "Privileged-access review sprint")
     ("body" . "Account inventory, stale privilege findings, MFA/vaulting gaps, remediation tracker. Fixed scope, 3-5 days."))
    (("n" . "02")
     ("title" . "IAM operations runbook pack")
     ("body" . "Joiner/mover/leaver, emergency access, recertification, evidence collection, escalation flow. Fixed scope, 3-7 days."))
    (("n" . "03")
     ("title" . "VAPT remediation command centre")
     ("body" . "Finding ownership, severity/SLA tracker, evidence standard, weekly closure report. Weekly retainer."))
    (("n" . "04")
     ("title" . "Access-review automation")
     ("body" . "CSV/API ingestion, dormant-account rules, exception report, repeatable CLI. Paid discovery plus implementation."))
    (("n" . "05")
     ("title" . "PDPA pre-commit control")
     ("body" . "Repository scan, rule tuning, CI gate, SARIF/audit output. Fixed-fee pilot."))))

(defparameter +hire-proof+
  '((("name" . "pdpa-sg")
     ("desc" . "Singapore PDPA toolkit: NRIC Mod-11 scanning, PII redaction, obligation checklist.")
     ("outcome" . "CI-green — audits every post on this site.")
     ("url" . "https://github.com/nurazhardotcom/pdpa-sg"))
    (("name" . "pam-audit")
     ("desc" . "Access-review engine: joiner/mover/leaver evidence trails.")
     ("outcome" . "CI-green, zero kondo warnings.")
     ("url" . "https://github.com/nurazhardotcom/pam-audit"))
    (("name" . "identity-control-plane")
     ("desc" . "Enforcement API with fail-closed OPA authorization.")
     ("outcome" . "CI-green, zero kondo warnings.")
     ("url" . "https://github.com/nurazhardotcom/identity-control-plane"))
    (("name" . "identity-policy-as-code")
     ("desc" . "OPA/Rego gates for Terraform and access policy.")
     ("outcome" . "CI-green, zero kondo warnings.")
     ("url" . "https://github.com/nurazhardotcom/identity-policy-as-code"))))

(defun render-hire-html ()
  "Render the standalone Hire page: offer, proof, trial terms, contact."
  (let* ((title "Hire me — Platform/DevSecOps Track + PAM/IAM Operations | Nur Azhar")
         (description "Fixed-scope sprints plus contract hire: privileged-access reviews, IAM runbooks, VAPT closure tracking, access-review automation, PDPA gates. Platform/DevSecOps retraining completed (Lithan diploma awarded 25 Jul 2026). Singapore citizen, available immediately for remote APAC/global or SG hybrid.")
         (url (cat *base-url* "/hire"))
         (contact-cta "mailto:career@nurazhar.com?subject=Paid%20trial%20inquiry%20—%20IAM%20automation")
         (json-ld-data (list (cons "@context" "https://schema.org")
                             (cons "@type" "WebPage")
                             (cons "name" title)
                             (cons "description" description)
                             (cons "url" url)
                             (cons "about" (list "PAM operations hiring"
                                                 "Access reviews"
                                                 "Policy-as-code"
                                                 "VAPT closure"
                                                 "PDPA compliance"
                                                 "Contract sprints"
                                                 "Platform/DevSecOps retraining")))))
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
                                  "Platform/DevSecOps retraining + PAM/IAM operations — sprints and contract, available immediately")
                             (%el "p" '( ("class" . "hero-bio"))
                                  "Singapore citizen, available immediately. I run privileged-access operations — safe/vault access, session review, recertification, RSA MFA, AD administration — and close the loop with Tenable scans, Guardium, EDR triage and VAPT remediation tracking. For consultancies and teams: white-label sprint delivery with audit-ready evidence. Remote APAC/global contract with UTC+8 and EMEA overlap; Singapore hybrid considered. Retraining toward platform engineering — Kubernetes, Terraform/OpenTofu and CI/CD.")
                             (%el "div" '( ("class" . "hero-cta"))
                                  (%el "a" (list (cons "class" "cta-primary")
                                                  (cons "href" contact-cta))
                                       "Start a trial conversation"
                                       (%el "span" '( ("class" . "cta-arrow")) "→"))
                                  (%el "a" '( ("class" . "cta-secondary")
                                              ("href" . "https://github.com/nurazhardotcom")
                                              ("target" . "_blank")
                                              ("rel" . "noopener noreferrer"))
                                       "Inspect the proof repos"
                                       (%el "span" '( ("class" . "cta-arrow")) "→"))))
                        (%el "section" '( ("class" . "home-section"))
                             (%el "h2" '( ("class" . "section-title"))
                                  "Contract sprints — fixed scope, evidence out")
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
                                  "Proof — live code, not slides")
                             (%el "p" '( ("class" . "section-lede"))
                                  "Every repo runs its test suite in CI on each push — check the badge on main. Portfolio labs are labelled as such; paid production experience and independent labs are kept separate.")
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
                                          +hire-proof+)))
                        (%el "section" '( ("class" . "home-section contact"))
                             (%el "h2" '( ("class" . "section-title")) "Trial terms")
                             (%el "p" '( ("class" . "contact-lede"))
                                  "S$5,000 fixed — two weeks, fixed scope, 50% deposit to start and 50% on delivery. Work starts within one week of deposit. You keep everything produced: code, docs, pipeline configs. This trial is not salary.")
                             (%el "p" '( ("class" . "contact-lede"))
                                  "Also open to PAM/IAM operations and SecOps contracts via SG payroll, employer-of-record, or B2B contractor agreement — remote APAC/global with UTC+8 and EMEA overlap, or Singapore hybrid. Clarify currency, payment cycle, tax responsibility, CPF treatment, equipment, data-residency and permitted work location before signing.")
                             (%el "p" '( ("class" . "contact-lede"))
                                  "What I will not sell: greenfield Vault/DR deployment, CPM/PSM/PVWA administration, Conjur production, HA/DR, or platform migration I did not personally execute. Adjacent work I do sell: operations, controls, evidence, reviews, scripting and remediation.")
                             (%el "p" '( ("class" . "contact-lede"))
                                   "Scope is fixed in a signed one-pager before work begins.")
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
