# What should nurazhar.com change in the frontend next? {#frontend-next}

The site is already lean — the homepage is **4.5 KB gzip** — so the remaining wins are discovery, caching and accessibility, not more byte-shaving.

- A 177-post `/blog` page with no search and no pagination is 24 KB gzip of links the reader can only scroll.
- 16.5 KB of the homepage's ~28 KB gzip is `htmx.min.js`, loaded on every page for the single `hx-boost` attribute on `<body>`.
- Every asset is served `max-age=600` while `styles.css` already carries a hash query — so versioned files revalidate for no reason.
- `/archive` and `/TOPICS` answer **200 with a meta refresh**, not a 301: the `_redirects` file is copied to `docs/` but GitHub Pages ignores it.

@answer scope="measured 2026-11-22 · live nurazhar.com · GitHub Pages origin"
@meta locale=en

## What is the page cost today? {#budget}

@facts id=budget
| home HTML | 15,363 B raw · 4,511 B gzip |
| styles.css | 39,846 B raw · 7,067 B gzip |
| htmx.min.js | 50,917 B raw · 16,539 B gzip |
| blog listing | 71,094 B raw · 24,227 B gzip |
| images | inline SVG only, zero `<img>` tags |

| Asset | Homepage share of ~28 KB gzip | Verdict |
| --- | --- | --- |
| HTML | 4.5 KB | {good:already small} |
| CSS | 7.1 KB, hash-versioned | {good:already small} |
| htmx | 16.5 KB | {caution:58% of the JS budget for one attribute} |
| Google Fonts | 1 blocking CSS + 5 woff2, third origin | {caution:two extra RTTs} |

## What should be done first? {#rank}

| # | Proposal | Evidence | Effort | Payoff |
| --- | --- | --- | --- | --- |
| 1 | Real 301s and long-lived asset caching behind Cloudflare | `_redirects` is dead on Pages; `/archive` returns 200 | medium | {good:link equity + repeat-visit speed} |
| 2 | Static site search over a JSON index | 177 posts, 506 tags, zero `<form>` on any page | medium | {good:biggest UX gap} |
| 3 | Paginate or year-group `/blog` | 71 KB single scroll, 177 cards | low | {good:shorter path to old posts} |
| 4 | Self-host the two font families | render-blocking CSS from `fonts.googleapis.com` | low | {good:one origin less, privacy} |
| 5 | Keep or replace htmx | 16.5 KB gzip for `hx-boost` only | low | {caution:decide by measuring} |
| 6 | Accessibility pass | no skip link, no `aria-current`, no nav label | low | {good:cheap and real} |
| 7 | Drop the `Cache-Control` meta tag | contradicts `max-age=600`, ignored by browsers | trivial | {good:less noise} |

## Why is caching the weakest link? {#caching}

```http
HTTP/2 200
content-type: text/html;charset=utf-8
cache-control: max-age=600
```

The same header comes back for `styles.css?v=3c164d57af`, `htmx.min.js` and `og.png`. GitHub Pages gives no way to change it; a Cloudflare proxy in front would let you set `immutable` on the hashed assets, serve real 301s, and keep the 600-second HTML revalidation.

@callout id=caching-note level=warning title="Redirect stubs are not redirects" text="Every legacy path in `site/assets/redirects.txt` becomes an HTML page with a meta refresh, so the browser reports a 200 and a crawler sees a soft redirect. Moving the same 40 rules to Cloudflare rules restores the 301 the file already claims."

## Which accessibility gaps are cheapest? {#a11y}

- [ ] Add a skip link to `#main` (the target already exists on every page).
- [ ] Mark the current page with `aria-current="page"` in the nav.
- [ ] Give the nav an `aria-label` so screen readers announce it by name.
- [ ] Set the initial theme from `prefers-color-scheme` — today `<html>` carries no `data-theme`, so the first toggle click always forces dark, even on a light-preferring OS.
- [ ] Remove `<meta http-equiv="Cache-Control" content="no-cache, must-revalidate">`; browsers ignore it and it fights the real header.

## What would search look like? {#search}

@workflow id=search-panel title="Static search, no server"
| build | Emit the index | backend |
| browser | Match in the browser | frontend |
| open | Open the post | frontend |
| build > browser | search-index.json |
| browser > open | click |

@steps id=search-steps
| index | Emit a search index | A build step writes `docs/search-index.json` with title, slug, description and tags per post — roughly 20 KB gzip for 177 posts. | search-panel | build |
| match | Filter in the browser | Fetch the index on first focus, match on title and tags, render the same `post-card` markup already used on `/blog`. | search-panel | browser |
| land | Open a result | Plain links, so `hx-boost` keeps navigation instant and the page still works with JavaScript off, given a `<noscript>` fallback listing `/blog`. | search-panel | open |

## What stays as it is? {#keep}

| Area | Verdict |
| --- | --- |
| Images | {good:inline SVG, no layout shift, no raster payload} |
| Head metadata | {good:canonical, OG, Twitter card, RSS alternate, JSON-LD all present} |
| Thin tag pages | {good:noindexed below 3 posts, dropped from sitemap} |
| 404 | {good:branded, 5.3 KB} |
| HTML size | {good:4.5 KB gzip, hash-versioned CSS} |
