# Is `site/` in the security-tools repo the source of nurazhar.com? {#site-source}

Yes. `site/` holds the copy and the Lisp templates; `docs/` holds the 1,277 generated files that GitHub Pages serves as https://nurazhar.com.

- Pages is configured to publish branch `main`, folder `/docs`, with the custom domain `nurazhar.com`.
- `bin/site build` reads `site/` and writes `docs/`; no page in `docs/` is hand-edited.
- The live site's `/build.json` and `/version.json` are byte-identical to the ones in `docs/` at `HEAD` (`b2626945`), so the deployed copy is this checkout.

@answer scope="repository nurazhardotcom/security-tools at b2626945 · 22 Nov 2026"
@meta locale=en

## How does a change get from `site/` to the browser? {#pipeline}

@workflow id=site-pipeline title="Source to live page"
| src | site/ copy + templates | backend |
| gen | bin/site build | backend |
| out | docs/ 1,277 files | database |
| pages | GitHub Pages main:docs | cloud |
| live | nurazhar.com | external |
| src > gen | | |
| gen > out | writes | emphasis |
| out > pages | commit and push | |
| pages > live | serves | |

## What lives where? {#roles}

| Directory | Role | Changed by |
| --- | --- | --- |
| `site/posts`, `site/notes` | Markdown sources for each page | by hand |
| `site/src/*.lisp` | generator: `templates.lisp`, `markdown.lisp`, `build.lisp` | by hand |
| `site/gates` | build and deploy checks | by hand |
| `docs/` | built site: HTML, JSON, `llms.txt`, feeds | `bin/site build` only {caution:never edit} |

## Which facts settle the question? {#evidence}

@facts id=verdict
| item | value |
| Pages source | `main` → `/docs` |
| Domain | `nurazhar.com`, HTTPS approved |
| Live `/build.json` commit | `ad3671c` |
| Commit at `HEAD` | `b2626945` |

## How do I check it myself? {#check}

- [ ] Run `git -C /var/home/nurazhar/security-tools status --porcelain` — no uncommitted page.
- [ ] Run `curl -s https://nurazhar.com/build.json` and compare with `docs/build.json`; both must read the same JSON.
- [ ] Run `gh api repos/nurazhardotcom/security-tools/pages --jq .source` — expect `main` and `/docs`.
- [ ] After changing `site/`, run `./bin/site build` then `./bin/site stamp`; never edit `docs/*.html`.

## What could mislead a reviewer? {#caveat}

@callout id=stamp-gap level=warning title="A synced checkout is not a fresh deploy"
| The commit in `docs/build.json` (`ad3671c`) is older than `HEAD` (`b2626945`), a docs-only restamp. Compare the two JSON files, not the commit hashes. |
