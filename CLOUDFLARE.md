# Putting Cloudflare in front of nurazhar.com

GitHub Pages serves the site correctly, but it fixes two things we cannot:

- every response carries `cache-control: max-age=600`, including
  `styles.css?v=<hash>`, `/fonts/*.woff2` and `/htmx.min.js`;
- `docs/_redirects` is copied but ignored, so each legacy path answers **200 with a
  meta refresh** instead of a 301.

A free Cloudflare zone fixes both without changing the build.

## Order of operations (the certificate depends on it)

1. **Custom domain first, already done.** `gh api repos/nurazhardotcom/security-tools/pages`
   reports `cname: nurazhar.com`, `https_certificate` issued. Do this before proxying,
   or GitHub cannot validate the domain.
2. Add the zone to Cloudflare and import the existing DNS records.
3. Point the apex at GitHub with a proxied `CNAME nurazhardotcom.github.io`
   (Cloudflare flattens it) or the four Pages `A` records, orange cloud on.
4. Set SSL/TLS mode to **Full (strict)**. GitHub serves a valid certificate for the
   custom domain, so strict works.
5. Keep "Always Use HTTPS" on; `https://nurazhar.com/` is the canonical host
   (there is no `www` record).

## Cache rules (Cache → Rules)

| Expression | Edge TTL | Why |
| --- | --- | --- |
| `http.request.uri.path matches "^/(fonts/|styles.css|htmx.min.js|search.js)"` | 1 year, immutable | filenames are content-addressed, or the CSS carries `?v=<sha>` |
| `http.request.uri.path in {"/search-index.json" "/feed.xml" "/sitemap.xml"}` | 1 hour | changes only on a build |
| everything else (`text/html`) | 10 minutes | matches today's behaviour |

## Bulk redirects (Rules → Redirects → Bulk)

Generate the CSV and upload it as a Bulk Redirect list:

```sh
bin/cloudflare-redirects > /tmp/nurazhar-redirects.csv
```

38 rules, including `/archive` and `/archive.html` → `/blog` and `/TOPICS` → `/blog`.
The meta-refresh stubs stay in `docs/` as a fallback for anything the edge misses.

## What to check afterwards

```sh
curl -sI https://nurazhar.com/archive | head -3        # expect 301, not 200
curl -sI https://nurazhar.com/fonts/inter-latin.woff2 | grep -i cache-control
curl -s  https://nurazhar.com/version.json            # still the current commit
```

If the certificate misbehaves after the flip, set SSL/TLS to Full (not strict) until
GitHub re-issues, then tighten it again.
