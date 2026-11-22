# Frontend pass — what is done, what is not

Ledger for the change set approved as "approve all" on 2026-11-22. Each row has the
command that proves it, so the state is checkable without this session.
The prose report lives in `frontend-review.archify.md` (render: `frontend-review.html`).

## Done and live

| # | Item | Where it lives | Proof |
| --- | --- | --- | --- |
| 1 | Site search | `site/assets/search.js`, `write-search-index` in `site/src/build.lisp`, `/search-index.json` emitted per build | `curl -sI https://nurazhar.com/search-index.json` → 200, `grep -c write-search-index site/src/build.lisp` → 2 |
| 2 | Self-hosted fonts | `site/assets/fonts/*.woff2` → `docs/fonts/`, `@font-face` in `styles.css`, one `preload` in `common-head` | `curl -s https://nurazhar.com/ \| grep -c fonts.googleapis` → 0 |
| 3 | Deferred htmx | `+htmx-loader+` and `%shellify` in `site/src/build.lisp` | `curl -s https://nurazhar.com/ \| grep -c 'src="/htmx.min.js" defer'` → 0 |
| 4 | Blog grouped by year | `%post-year`, `%blog-groups`, `%year-nav` in `site/src/templates.lisp` | `curl -s https://nurazhar.com/blog \| grep -o 'id="y[0-9]*"'` |
| 5 | Accessibility pass | shell adds skip link, `aria-label="Main"`, `aria-current="page"` | `curl -s https://nurazhar.com/ \| grep -c skip-link` → 1 |
| 6 | `Cache-Control` meta removed | `common-head` in `site/src/templates.lisp` no longer emits it | `grep -c 'http-equiv' site/src/templates.lisp` → 1, and that one is a comment |
| 7 | Cloudflare plan dropped | `CLOUDFLARE.md` and `bin/cloudflare-redirects` deleted on request | `ls CLOUDFLARE.md bin/cloudflare-redirects` → both absent |

Earlier, same session, already live: `/archive` renamed to `/blog` with one-hop stubs,
`/TOPICS` links removed, and one shared `(main-nav)` across all 638 rendered pages.

## Deliberately not done

| Item | Why | Trigger to do it |
| --- | --- | --- |
| Pagination of `/blog` | 177 posts, 24 KB gzip — the year groups give the jump the split was meant to give | past roughly 400 posts, or a second year |
| `prefers-color-scheme` first paint | the toggle reads `localStorage`; a wrong default overrides a returning reader's stored choice | when the toggle grows a "System" option |
| Real 301s / immutable caching | GitHub Pages owns the headers and has no rule engine; dropped at the operator's request rather than worked around | a host with a rule engine |

## Verification in one line

```sh
./bin/site test   # 6 gates: dates, listings sync, links, content, spelling, stamp
```

The stamp is expected to trail HEAD by one docs-only commit; the gate says so by name.
