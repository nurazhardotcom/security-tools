# Frontend pass — what is done, what is not

Ledger for the change set approved as "approve all" on 2026-11-22, then extended
under "make all done" the same day. Each row carries the command that proves it.
The reasoning lives in `frontend-review.archify.md` (rendered: `frontend-review.html`).

## Done and live

| # | Item | Where it lives | Proof |
| --- | --- | --- | --- |
| 1 | Site search | `site/assets/search.js`, `write-search-index` + `docs/search-index.json` | `curl -sI https://nurazhar.com/search-index.json` → 200 |
| 2 | Self-hosted fonts | `site/assets/fonts/*.woff2` → `docs/fonts/`, `@font-face` in `styles.css`, one `preload` | `curl -s https://nurazhar.com/ \| grep -c fonts.googleapis` → 0 |
| 3 | Deferred htmx | `+htmx-loader+` in `site/src/build.lisp` | `curl -s https://nurazhar.com/ \| grep -c 'src="/htmx.min.js" defer'` → 0 |
| 4 | Blog grouped by year | `%post-year`, `%blog-groups`, `%year-nav` | `curl -s https://nurazhar.com/blog \| grep -o 'id="y[0-9]*"'` |
| 5 | Blog paginated | `+blog-pagesize+` (25), `%blog-chunks`, `generate-blog-pages`, `/blog/N` + `/blog/N/index.html` stubs, `%blog-pager` | `curl -sI https://nurazhar.com/blog/2` → 200; `grep -o 'Page 8 of 8' docs/blog/8.html` |
| 6 | Theme follows the OS | `+theme-toggle-script+` reads `prefers-color-scheme` when nothing is stored, and the shell puts it in `<head>` so there is no flash | `grep -c prefers-color-scheme docs/index.html` → 1 |
| 7 | Accessibility pass | shell: skip link, `aria-label="Main"`, `aria-current` (also on `/blog/N`), one `(main-nav)` site-wide | `curl -s https://nurazhar.com/ \| grep -c skip-link` → 1 |
| 8 | Cache-busting complete | `/styles.css?v=<sha>`, `/search.js?v=<sha>`, `/fonts/*.woff2?v=<sha>` (the last rewritten into the copied CSS at build time) | `grep -o 'woff2?v=[a-z0-9]*' docs/styles.css` |
| 9 | `Cache-Control` meta removed | `common-head` no longer emits it | `grep -c http-equiv site/src/templates.lisp` → 1, and that one is a comment |
| 10 | Cloudflare plan dropped | `CLOUDFLARE.md`, `bin/cloudflare-redirects` deleted on request | `ls CLOUDFLARE.md bin/cloudflare-redirects` → absent |

Earlier in the same session: `/archive` renamed to `/blog` with one-hop stubs, `/TOPICS`
links removed, one shared nav across every rendered page, and the ledger you are reading.

## Not done, because the host owns it

| Item | Why it cannot be done here |
| --- | --- |
| Real 301s for the 38 legacy paths | GitHub Pages has no rule engine; each path is a 200 serving a meta refresh. `/archive` and `/TOPICS` behave the same way by design. |
| Longer `max-age` on assets | Pages fixes `cache-control: max-age=600` for every file. The query-string busters now exist, so a host that lets you set headers would make them pay off immediately. |

## Verification in one line

```sh
./bin/site test   # 6 gates: dates, listings sync, links, content, spelling, stamp
```

The stamp is expected to trail HEAD by one docs-only commit; the gate says so by name.
