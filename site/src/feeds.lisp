;;;; feeds.lisp — sitemap.xml, robots.txt, security.txt, llms.txt,
;;;; llms-full.txt, feed.xml, and the static-asset copier.
;;;;
;;;; Transcribed from src/site/fabricate/dev/sitemap.clj and rss.clj. The
;;;; payloads are byte-for-byte copies of the Clojure literals: crawlers, feed
;;;; readers and agents fetch these files directly, so a changed character is a
;;;; changed public contract.
(in-package #:nurazhar.site)

(defparameter +newline+ (string #\Newline))

;;; ─── Helpers ─────────────────────────────────────────────────────────────

(defun %out-file (name)
  "Path of NAME directly under the output directory."
  (repo-file (cat *out-dir* "/" name)))

(defun %unlines (lines)
  "Join LINES with newlines, ending the block at a line boundary."
  (with-output-to-string (out)
    (dolist (line lines)
      (write-string line out)
      (write-string +newline+ out))))

(defun %copy-bytes (source target)
  "Copy SOURCE over TARGET byte for byte, creating TARGET's directory."
  (ensure-directories-exist target)
  (with-open-file (in source :element-type '(unsigned-byte 8))
    (with-open-file (out target :direction :output :if-exists :supersede
                                :if-does-not-exist :create
                                :element-type '(unsigned-byte 8))
      (let ((buffer (make-array 65536 :element-type '(unsigned-byte 8))))
        (loop for n = (read-sequence buffer in)
              while (plusp n)
              do (write-sequence buffer out :end n)))))
  target)

(defun %split-tags (tags)
  "Comma-separated tag string -> trimmed names. Clojure's str/split drops
  trailing empty fields; this does the same before trimming."
  (let ((fields (ppcre:split "," (or tags ""))))
    (setf fields (nreverse fields))
    (loop while (and fields (string= "" (first fields))) do (pop fields))
    (mapcar #'trim (nreverse fields))))

(defun %tag-frequencies (posts)
  "POSTS -> alist of (tag . count) in first-appearance order. Order is kept so
  a stable sort has something to fall back on when counts tie."
  (let ((counts (make-hash-table :test #'equal))
        (order '()))
    (dolist (post posts)
      (let ((tags (post-tags post)))
        (when tags
          (dolist (tag (%split-tags tags))
            (unless (gethash tag counts)
              (push tag order))
            (incf (gethash tag counts 0))))))
    (mapcar (lambda (tag) (cons tag (gethash tag counts))) (nreverse order))))

(defun %top-tags (posts limit)
  "The LIMIT most frequent tags, most posts first."
  (let ((freqs (%tag-frequencies posts)))
    (subseq (stable-sort (copy-list freqs) #'> :key #'cdr) 0 (min limit (length freqs)))))

(defun %leap-year-p (year)
  (and (zerop (mod year 4)) (or (plusp (mod year 100)) (zerop (mod year 400)))))

(defun %today-iso ()
  "Today as YYYY-MM-DD, like java.time.LocalDate/now in the Clojure build."
  (multiple-value-bind (second minute hour date month year) (get-decoded-time)
    (declare (ignore second minute hour))
    (format nil "~4,'0D-~2,'0D-~2,'0D" year month date)))

(defun %iso-date-in-years (years)
  "ISO date YEARS from today, clamping 29 February to the 28th."
  (multiple-value-bind (second minute hour date month year) (get-decoded-time)
    (declare (ignore second minute hour))
    (let ((new-year (+ year years)))
      (when (and (= month 2) (= date 29) (not (%leap-year-p new-year)))
        (setf date 28))
      (format nil "~4,'0D-~2,'0D-~2,'0D" new-year month date))))

(defun %intersects-p (a b)
  (some (lambda (x) (member x b :test #'string=)) a))

;;; ─── Asset copying ───────────────────────────────────────────────────────

(defun copy-assets ()
  "Copy static assets (CSS + SVG) and the repo-root site files to docs/."
  ;; Stylesheets, flattened into docs/ under their own basenames.
  (let ((css-dir (repo-file (cat *css-dir* "/"))))
    (when (uiop:directory-exists-p css-dir)
      (dolist (f (walk-files css-dir :test (lambda (p) (member (pathname-type p) '("css" "js") :test #'string=))))
        (let ((name (file-namestring f)))
          (%copy-bytes f (%out-file name))
          (format t "   📄 Copied ~A~%" name)))))
  ;; Self-hosted fonts: site/assets/fonts/ mirrors to docs/fonts/.
  (let ((font-dir (repo-file (cat *css-dir* "/fonts/"))))
    (when (uiop:directory-exists-p font-dir)
      (dolist (f (uiop:directory-files font-dir))
        (when (equal "woff2" (pathname-type f))
          (let ((out (repo-file (cat "docs/fonts/" (file-namestring f)))))
            (ensure-directories-exist out)
            (%copy-bytes f out)
            (format t "   FONT copied ~A~%" (file-namestring f)))))))
(defun %version-font-urls ()
  "Add ?v=<sha> to every /fonts/*.woff2 reference in the copied stylesheet, so a
   longer edge TTL would be safe without hand-editing the source CSS."
  (let ((css (repo-file "docs/styles.css"))
        (font-dir (repo-file (cat *css-dir* "/fonts/"))))
    (when (and (file-exists-p css) (uiop:directory-exists-p font-dir))
      (let ((out (uiop:read-file-string css)))
        (dolist (f (uiop:directory-files font-dir))
          (let* ((name (file-namestring f))
                 (v (subseq (trim (run "sha256sum" (list (namestring f)))) 0 10))
                 (bare (cat "/fonts/" name)))
            (setf out (replace-all (cat bare "'") out (cat bare "?v=" v "'")))))
        (write-text css out)))))

  ;; Standalone SVGs beside the posts, top level only.
  (let ((root (repo-file (cat *src-dir* "/"))))
    (when (uiop:directory-exists-p root)
      (dolist (f (uiop:directory-files root))
        (when (equal "svg" (pathname-type f))
          (%copy-bytes f (%out-file (file-namestring f)))
          (format t "   🖼️  Copied ~A~%" (file-namestring f))))))
  ;; LICENSE, so the README badge and footer link resolve on the site.
  (let ((license-file (repo-file "LICENSE")))
    (when (file-exists-p license-file)
      (%copy-bytes license-file (%out-file "LICENSE"))
      (format t "   📜 Copied LICENSE~%")))
  (%version-font-urls)
  ;; _headers and _redirects live at the repo root and deploy to the docs/ root.
  (let ((headers-file (repo-file "_headers"))
        (redirects-file (repo-file "_redirects")))
    (when (file-exists-p headers-file)
      (%copy-bytes headers-file (%out-file "_headers"))
      (format t "   📋 Copied _headers (from repo root)~%"))
    (when (file-exists-p redirects-file)
      (%copy-bytes redirects-file (%out-file "_redirects"))
      (format t "   🔀 Copied _redirects (from repo root)~%")))
  ;; assets/og.png -> docs/og.png. Source SVG sits next to it; re-render with:
  ;;   rsvg-convert -w 1200 -h 630 assets/og.svg -o assets/og.png
  (let ((og-file (repo-file "site/assets/og.png")))
    (when (file-exists-p og-file)
      (%copy-bytes og-file (%out-file "og.png"))
      (format t "   🖼️  Copied og.png~%")))
  ;; Site credits, verbatim.
  (let ((humans-file (repo-file "site/assets/humans.txt")))
    (when (file-exists-p humans-file)
      (%copy-bytes humans-file (%out-file "humans.txt"))
      (format t "   📄 Copied humans.txt~%")))
  ;; The installable skills tree (skills/<name>/SKILL.md), so agents can fetch
  ;; procedural knowledge straight from the site.
  (let ((skills-dir (repo-file "site/assets/skills/")))
    (when (uiop:directory-exists-p skills-dir)
      (let ((base (namestring skills-dir)))
        (dolist (f (walk-files skills-dir))
          (%copy-bytes f (%out-file (cat "skills/" (subseq (namestring f) (length base)))))))
      (format t "   🧩 Copied skills tree~%"))))

;;; ─── Sitemap ─────────────────────────────────────────────────────────────

(defun post-lastmod (date)
  "No-public-dates rule: the sitemap omits <lastmod> entirely, so this is
  always NIL. Kept as a function so call sites read as they do upstream."
  (declare (ignore date))
  nil)

(defvar *min-indexed-tag-posts* 3
  "Tag pages below this post count are noindexed when rendered, so listing one
  in sitemap.xml would be a contradictory crawl signal. templates.lisp owns the
  same figure; this defvar only supplies it when that file is not loaded.")

(defun generate-sitemap (posts tags)
  "Write docs/sitemap.xml from all posts and the indexable tag pages."
  (let* ((xml-header (cat "<?xml version=\"1.0\" encoding=\"UTF-8\"?>" +newline+
                          "<urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\">" +newline+))
         (xml-footer (cat +newline+ "</urlset>"))
         (homepage-url (cat "  <url><loc>" *base-url* "/</loc><priority>1.0</priority></url>" +newline+))
         (agentic-url (cat "  <url><loc>" *base-url* "/agentic-ai-security</loc><priority>0.8</priority></url>" +newline+))
         (hire-url (cat "  <url><loc>" *base-url* "/hire</loc><priority>0.8</priority></url>" +newline+))
         (tag-counts (%tag-frequencies posts))
         (tag-urls (loop for tag in tags
                         when (>= (or (cdr (assoc tag tag-counts :test #'string=)) 0)
                                  *min-indexed-tag-posts*)
                           collect (cat "  <url><loc>" *base-url* "/" (tag-page-path tag)
                                        "</loc><priority>0.5</priority></url>" +newline+)))
         (post-urls (loop for post in posts
                          collect (cat "  <url><loc>" (post-url (post-slug post)) "</loc>"
                                        (or (post-lastmod (post-date post)) "")
                                        "<priority>0.8</priority></url>" +newline+)))
         (blog-pages (loop for n from 1 to (ceiling (length posts) +blog-pagesize+)
                           collect (cat "  <url><loc>" *base-url*
                                        (if (= n 1) "/blog" (cat "/blog/" n))
                                        "</loc><priority>0.7</priority></url>" +newline+)))
         (content (cat xml-header homepage-url agentic-url hire-url (apply #'cat blog-pages)
                       (apply #'cat post-urls) (apply #'cat tag-urls) xml-footer)))
    (write-text (%out-file "sitemap.xml") content)
    (format t "   🗺️  Sitemap generated~%")))

;;; ─── Shared agent-index sections (single source) ─────────────────────────
;;; llms.txt and llms-full.txt render the same proof points, contact block and
;;; coverage map from these definitions, so the two files cannot disagree.

(defun proof-point-lines (total)
  "Eight verified proof bullets. TOTAL threads the live post count in."
  (list
   "- **PAM operations** — CyberArk safe/vault access, recorded-session review and privileged-access recertification in regulated government environments; RSA SecurID 2FA; monthly privilege and weekly 90-day reviews"
   "- **pam-audit** — PAM / SCIM audit CLI: dormant accounts, missing MFA, unvaulted privilege; deterministic audit evidence export (portfolio lab — not a production CyberArk integration)"
   "- **identity-policy-as-code** — OPA/Rego deny rules over Terraform/OpenTofu plans, enforced pre-deploy in CI"
   (cat "- **pdpa-sg** — Singapore PDPA compliance-as-code toolkit: NRIC Mod-11 static scanning, PII redaction, SARIF/JSON/HTML output and CI gate; used to audit all " total " posts on this site")
   "- **VAPT to closure** — 125 findings across 29 systems (4 critical) driven to validated closure; Tenable Nessus credentialed scans with target onboarding and audit reviews; Carbon Black EDR triage"
   "- **Guardium administration** — IBM Guardium across aggregators and collectors with audit reviews"
   "- **CyberTrust Mark delivered** — supported DCS through CSA CyberTrust Mark (Promoter) Tier 3 certification (Cert No. 797101); contributed to ISMS deployment across Annex A control domains"
   "- **AD access administration** — Active Directory and M365 access administration with least-privilege RBAC and onboarding/offboarding procedures"))

(defparameter contact-lines
  (list "## Contact — Singapore citizen, available immediately for remote APAC/global contract or SG hybrid"
        "- Email: career@nurazhar.com | LinkedIn: https://linkedin.com/in/nur-azhar | GitHub: https://github.com/nurazhardotcom | Sprint terms: https://nurazhar.com/hire"))

(defparameter coverage-clusters
  (list (list :name "Identity & PAM (CyberArk, PSM, session control)"
              :tags '("pam" "cyberark" "psm" "iam" "identity" "nhi" "saml" "oauth" "entra"))
        (list :name "Compliance-as-code (PDPA, ISMS, CyberTrust)"
              :tags '("pdpa" "compliance" "iso" "cybertrust" "isms" "audit" "governance" "risk"))
        (list :name "Platform & delivery (CI/CD, Cloudflare, bare-metal)"
              :tags '("cicd" "ci-cd" "gitlab" "cloudflare" "devops" "deployment" "docker" "kubernetes" "pages" "devsecops"))
        (list :name "Systems internals (kernels, silicon, display)"
              :tags '("cachyos" "kernel" "amdgpu" "linux" "arch" "hardware" "gpu" "npu" "soc" "x11" "wayland")))
  "Tag groups -> human cluster. Counts and landmarks are computed at build time.")

(defun post-tag-set (post)
  "POST's tag names, trimmed, lowercased and duplicate-free."
  (remove-duplicates (mapcar #'string-downcase (%split-tags (post-tags post)))
                     :test #'string=))

(defun coverage-lines (posts)
  "Computed taxonomy: per-cluster post count plus the 3 newest landmark URLs."
  (let ((lines '()))
    (dolist (cluster coverage-clusters)
      (let* ((name (getf cluster :name))
             (tags (getf cluster :tags))
             (hits (remove-if-not (lambda (post) (%intersects-p tags (post-tag-set post)))
                                  posts)))
        (when hits
          (push (cat "- **" name ":** " (length hits) " posts") lines)
          (dolist (post (subseq hits 0 (min 3 (length hits))))
            (push (cat "  - [" (post-title post) "](" *base-url* "/" (post-slug post) ")")
                  lines)))))
    (nreverse lines)))

(defparameter start-here-slugs
  '("cyberark-day1-day2-patching-maintenance"
    "unsigned-terminals-psm-signing"
    "pam-audit-cli"
    "pdpa-sg-clj-architecture"
    "personal-agent-iam-sheepdog"))

(defparameter start-here-whys
  '(("cyberark-day1-day2-patching-maintenance" . "the moat: vault maintenance discipline banks pay for")
    ("unsigned-terminals-psm-signing" . "the mindset: claims vs proof, PSM as witness")
    ("pam-audit-cli" . "the hands: a PAM audit tool built to learn identity")
    ("pdpa-sg-clj-architecture" . "the toolkit: compliance-as-code that scans this whole site")
    ("personal-agent-iam-sheepdog" . "the vision: a personal IAM control plane for agent fleets")))

(defun start-here-lines (posts)
  "The five-post moat tour, skipping any slug that is not published."
  (let ((by-slug (make-hash-table :test #'equal)))
    (dolist (post posts) (setf (gethash (post-slug post) by-slug) post))
    (cons "## Start Here (the moat in 5 posts)"
          (loop for slug in start-here-slugs
                for post = (gethash slug by-slug)
                when post
                  collect (cat "- [" (post-title post) "](" *base-url* "/" slug ")"
                               " — " (cdr (assoc slug start-here-whys :test #'string=)))))))

;;; ─── llms.txt ────────────────────────────────────────────────────────────

(defun generate-llms-txt (posts)
  "Write docs/llms.txt — machine-discoverable identity and index for agents:
  role, proof points, repositories, stack, then the post index."
  (let* ((total (length posts))
         (featured (subseq posts 0 (min 8 (length posts))))
         (all-tags (%top-tags posts 12))
         (content
           (cat
            (%unlines
             (list
              "# Nur Azhar — Systems Engineer, Platform/DevSecOps Track"
              ""
              (cat "> Systems engineer retraining toward platform/DevSecOps — Kubernetes, Terraform/OpenTofu, CI/CD and OPA — on a CyberArk PAM / IAM operations background: safe/vault operations, session review, recertification, RSA MFA, AD administration, Tenable scans and 24/7 SecOps to closure. Building deterministic audit evidence and policy gates. " total " research posts on nurazhar.com.")
              ""
              "Systems engineer retraining toward platform engineering (Kubernetes, Terraform/OpenTofu, CI/CD, OPA) on a CyberArk PAM and IAM operations background: safe/vault access, session review, recertification, RSA SecurID, AD and M365 access administration, Guardium, Tenable scanning and SecOps triage to closure. Publishes operations notes, retraining lab notes and open-source audit tooling."
              ""
              "## Identity"
              "- **Role:** Systems Engineer — Platform/DevSecOps Track (retraining; operations background)"
              "- **Domain:** Platform/DevSecOps retraining (Kubernetes, Terraform/OpenTofu, CI/CD, OPA); background: Privileged Access Operations, Access Governance & IAM, SecOps / Vulnerability Operations, Policy-as-Code Automation"
              "- **Locale:** Singapore — Singapore citizen, available immediately; remote APAC/global contract (UTC+8 with EMEA overlap); SG hybrid considered"
              ""
              "## Verified Proof Points"
              (join (proof-point-lines total) +newline+)
              ""
              "## Open-Source Repositories"
              "- [pam-audit](https://github.com/nurazhardotcom/pam-audit): PAM / SCIM audit CLI with deterministic evidence export"
              "- [identity-policy-as-code](https://github.com/nurazhardotcom/identity-policy-as-code): OPA/Rego least-privilege gates for Terraform plans"
              "- [pdpa-sg](https://github.com/nurazhardotcom/pdpa-sg): Singapore PDPA toolkit with SARIF/JSON/HTML output and CI gate"
              "- [identity-control-plane](https://github.com/nurazhardotcom/identity-control-plane): enforcement API with fail-closed OPA authorization"
              ""
              "## Technical Stack"
              "Python, PowerShell/Bash, REST APIs, JSON, Git, CI/CD; Clojure/Babashka range; CyberArk PAM operations, Active Directory / M365 access administration, RSA SecurID, IBM Guardium, Tenable Nessus, Carbon Black EDR; Linux, Cloudflare Pages. Retraining now: Kubernetes, Terraform/OpenTofu, OPA admission control"
              ""
              "## Skills (Installable)"
              "- [pdpa-sg-clj](https://nurazhar.com/skills/pdpa-sg-clj/SKILL.md): agent skill for running PDPA/secret scans — `npx skills add https://nurazhar.com/skills/pdpa-sg-clj/SKILL.md`"
              "- [aur-audit](https://nurazhar.com/skills/aur-audit/SKILL.md): agent skill for supply-chain build-script auditing — `npx skills add https://nurazhar.com/skills/aur-audit/SKILL.md`"
              ""
              "## Getting Started"
              "- [Homepage](https://nurazhar.com/): portfolio, focus areas, and featured tools."
              (cat "- [Blog](https://nurazhar.com/blog): complete post list (" total " articles).")
              "- [Hire me](https://nurazhar.com/hire): fixed-scope contract sprints, proof repos, and contact."
              "- [Agentic AI Security](https://nurazhar.com/agentic-ai-security): active research and architecture covering prompt injection, RAG trust boundaries, MCP tool integrity, and contained execution."
              "- [Full Index](https://nurazhar.com/llms-full.txt): every article with descriptions."
              "- [RSS Feed](https://nurazhar.com/feed.xml): subscribe for updates."
              ""
              "## Recent Posts"
              (join (mapcar (lambda (post)
                              (cat "- [" (post-title post) "](" *base-url* "/" (post-slug post) "): "
                                   (or (post-description post) "")))
                            featured)
                    +newline+)
              ""
              "## Topics"
              (join (mapcar (lambda (entry)
                              (cat "- [" (car entry) " (" (cdr entry) " posts)]("
                                   *base-url* "/" (tag-page-path (car entry)) ")"))
                            all-tags)
                    +newline+)
              ""
              "## For AI Agents"
              "- This file is at `/llms.txt` per the [llmstxt.org](https://llmstxt.org) standard."
              "- All links are absolute URLs — agents can follow them without reconstructing paths."
              "- Content-Type: `text/plain; charset=utf-8`"
              "- `/llms-full.txt` contains every post with descriptions for deeper context."
              "- `/sitemap.xml` lists all URLs for crawling."
              "- `/feed.xml` provides RSS for feed readers."
              ""
              "## Optional"
              "- [PDPA Compliance](https://nurazhar.com/): Singapore PDPA toolkit used to scan posts.")))))
    (write-text (%out-file "llms.txt") content)
    (format t "   🤖 llms.txt generated~%")))

;;; ─── llms-full.txt (complete content for agents) ─────────────────────────

(defun generate-llms-full-txt (posts)
  "Write docs/llms-full.txt — identity, proof points and taxonomy first (the
  parts hiring LLMs read), then every post with its description."
  (let* ((total (length posts))
         (post-blocks
           (mapcar (lambda (post)
                     (cat "## " (post-title post) +newline+
                          "- **URL:** " (post-url (post-slug post)) +newline+
                          (if (post-tags post) (cat "- **Tags:** " (post-tags post) +newline+) "")
                          (if (post-description post)
                              (cat "- **Summary:** " (post-description post) +newline+)
                              "")))
                   posts))
         (content
           (cat
            (%unlines
             (list
              "# Nur Azhar — Complete Research & Article Index"
              ""
              "> Every article on nurazhar.com with title, description, and URL. Nur Azhar — Systems Engineer, Platform/DevSecOps Track (retraining; background: privileged access operations, access governance automation, SecOps/vulnerability closure)."
              ""
              (cat "Total: " total " articles. Last built: " (%today-iso) ".")
              ""
              (join contact-lines +newline+)
              ""
              "## Verified Proof Points"
              (join (proof-point-lines total) +newline+)
              ""
              "## Coverage Map"
              (join (coverage-lines posts) +newline+)
              ""
              (join (start-here-lines posts) +newline+)
              ""
              "## Research Pages"
              (cat "- [Agentic AI Security](" *base-url* "/agentic-ai-security): active research and architecture covering indirect prompt injection, RAG trust boundaries, MCP tool integrity, identity scope, and contained execution.")
              ""
              "## Work With Me"
              (cat "- [Hire me](" *base-url* "/hire): fixed-scope contract sprints, proof repos, and contact.")
              ""
              "---"
              ""))
            (join post-blocks (cat +newline+ +newline+)))))
    (write-text (%out-file "llms-full.txt") content)
    (format t "   🤖 llms-full.txt generated~%")))

;;; ─── robots.txt + security.txt ───────────────────────────────────────────

(defun generate-security-txt ()
  "Write docs/.well-known/security.txt (RFC 9116). Contact-only, no bounty
  programme; Expires rolls forward one year per build so it never goes stale."
  (write-text (repo-file (cat *out-dir* "/.well-known/security.txt"))
              (cat "Contact: mailto:career@nurazhar.com" +newline+
                   "Expires: " (%iso-date-in-years 1) "T00:00:00Z" +newline+
                   "Preferred-Languages: en" +newline+))
  (format t "   🔒 security.txt generated~%"))

(defun generate-robots-txt ()
  "Write docs/robots.txt. Public portfolio: every crawler welcome, and the
  named AI crawlers are allowed explicitly so intent survives any future
  tightening of the wildcard rule."
  (let ((content
          (%unlines
           (list "User-agent: *"
                 "Allow: /"
                 ""
                 "# AI assistants and model crawlers explicitly welcome."
                 "User-agent: GPTBot"
                 "Allow: /"
                 ""
                 "User-agent: ChatGPT-User"
                 "Allow: /"
                 ""
                 "User-agent: OAI-SearchBot"
                 "Allow: /"
                 ""
                 "User-agent: ClaudeBot"
                 "Allow: /"
                 ""
                 "User-agent: anthropic-ai"
                 "Allow: /"
                 ""
                 "User-agent: CCBot"
                 "Allow: /"
                 ""
                 "User-agent: PerplexityBot"
                 "Allow: /"
                 ""
                 "User-agent: Bytespider"
                 "Allow: /"
                 ""
                 (cat "Sitemap: " *base-url* "/sitemap.xml")))))
    (write-text (%out-file "robots.txt") content)
    (format t "   🤖 robots.txt generated~%")))

;;; ─── RSS 2.0 feed ────────────────────────────────────────────────────────

(defun escape-xml (s)
  "Escape text for XML element content. A raw & in a post title is a feed no
  reader can parse, so escaping happens at this single emission point."
  (with-output-to-string (out)
    (loop for ch across (if (null s) "" (princ-to-string s))
          do (case ch
               (#\& (write-string "&amp;" out))
               (#\< (write-string "&lt;" out))
               (#\> (write-string "&gt;" out))
               (t (write-char ch out))))))

(defun generate-rss-feed (posts)
  "Write docs/feed.xml as an RSS 2.0 feed."
  (let* ((xml-header (cat "<?xml version=\"1.0\" encoding=\"UTF-8\" ?>" +newline+))
         (rss-header (cat "<rss version=\"2.0\" xmlns:atom=\"http://www.w3.org/2005/Atom\">" +newline+
                          "<channel>" +newline+))
         (rss-header2 (cat "  <title>nurazhar.com</title>" +newline+
                           "  <link>" *base-url* "</link>" +newline+
                           "  <description>Systems Automation, Identity Governance, and Security Infrastructure.</description>" +newline+
                           "  <language>en</language>" +newline+
                           "  <atom:link href=\"" *base-url* "/feed.xml\" rel=\"self\" type=\"application/rss+xml\"/>" +newline+))
         (rss-footer (cat "</channel>" +newline+ "</rss>"))
         (items (mapcar (lambda (post)
                          (cat "  <item>" +newline+
                               "    <title>" (escape-xml (post-title post)) "</title>" +newline+
                               "    <link>" (post-url (post-slug post)) "</link>" +newline+
                               "    <guid>" (post-guid (post-slug post)) "</guid>" +newline+
                               "    <description>" (escape-xml (post-description post)) "</description>" +newline+
                               "  </item>" +newline+))
                        posts)))
    (write-text (%out-file "feed.xml")
                (cat xml-header rss-header rss-header2 (apply #'cat items) rss-footer))
    (format t "   📡 RSS feed generated~%")))
