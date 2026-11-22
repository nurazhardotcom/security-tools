;;;; package.lisp — the single package for the site engine and its gates.
(defpackage #:nurazhar.site
  (:use #:cl)
  (:nicknames #:site)
  (:export
   ;; util
   #:*root* #:repo-file #:read-text #:write-text #:trim #:blankp
   #:split-lines #:join #:replace-all #:slugify #:run #:sh-out #:sha256-hex
   #:walk-files #:file-exists-p #:delete-file-if-exists #:json-parse
   #:*src-dir* #:*out-dir* #:*css-dir* #:*base-url* #:*build-id* #:build-id #:iso-timestamp #:head-commit-timestamp
   ;; html
   #:esc #:attr #:cat #:elem #:void-elem #:+void-elements+
   ;; frontmatter
   #:parse-frontmatter #:post #:make-post-p
   #:post-slug #:post-title #:post-date #:post-tags #:post-description
   #:post-published #:post-content #:post-file #:post-fields
   ;; markdown
   #:markdown->html
   ;; templates
   #:post-url #:post-guid #:tag-page-slug #:tag-page-path #:stamp-version!
   #:render-post-html #:render-index-html #:render-archive-html
   #:render-tag-html #:render-agentic-ai-security-html
   #:render-hire-html #:render-404-html #:common-head
   #:render-ve-specs! #:process-archify-blocks #:process-ve-blocks
   ;; feeds
   #:generate-rss-feed #:generate-sitemap #:generate-llms-txt
   #:generate-llms-full-txt #:generate-security-txt #:generate-robots-txt
   #:copy-assets
   ;; build
   #:discover-posts #:build #:clean-stale-diagrams #:assert-listings-in-sync!
   ;; cli
   #:main))
