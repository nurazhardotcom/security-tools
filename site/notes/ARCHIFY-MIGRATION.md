# Archify migration — decisions, conventions, security rules

> **SUPERSEDED 2026-11-13 — historical record only.** The diagram framework is
> now **Mermaid + Pele**: topology lives in a `mermaid` fence in the post and is
> rendered to inline SVG by `lisp/js/pele-render.mjs` at build time, with
> `visual-explainer` (`ve`) owning the prose layer. **archify is retired** and
> owns no topology. Every instruction below that assumes `skills/archify/`
> exists, that the build shells out to the archify node CLI, or that
> `posts/<slug>.archify/` IR drives rendering is **void** — that skill
> directory is gone and no post carries an `archify` fence. Two decisions below
> remain binding and are the only reason this file was not trashed: the **D2
> retirement (Phase 4, 2026-09-19)** still stands, and `archify-mobile.css`
> survives as the scaling stylesheet for inline SVGs. Do not reinstall archify.

Full migration of all diagrams (` ```d2 ` blocks, 169 posts / 553 blocks at survey)
to [archify](https://github.com/tt-a1i/archify). Strict sequence: each phase gates
the next; Phase 3 batches run one at a time. Approved 2026-09-10.

## Phase 0 decisions (locked)

| Decision | Pick | Why |
|---|---|---|
| Skill home | Repo-local `skills/archify/` + `skills-lock.json` | Reproducible, matches lock pattern, no global side effects |
| Node toolchain | Exception granted by operator 2026-09-10 | Renderer is Node-only; repo has Node v26.8.1, zero new installs |
| Embed format | Static SVG/PNG export inline + linked interactive HTML | Reuses `archify-mobile.css` scaling, zero iframe-sandbox risk on Cloudflare Pages |
| IR convention | `posts/<slug>.archify/<name>.<type>.json`, typed per `skills/archify/schemas/` | Co-located with post, one file per diagram, validated before render |
| Quality bar | `meta.quality_profile: showcase`, 9/9 artifact checks, 0 errors, 0 warnings | Upstream showcase acceptance, no exceptions |
| Telemetry | `ARCHIFY_UPDATE_CHECK_DISABLED=1` on every invocation | Upstream update checker phones home with IP/time metadata |

## Security rules — nothing that grows attack surface, digital or physical

Digital (automated by `bb ip-leak-scan` from Phase 1; hand-check transcripts):

- NEVER: real tailnet IPv4 (`100.x` host addresses), ULA IPv6 (`fd7a:`),
  MagicDNS FQDNs, raw `tailscale ip` / `tailscale status` output, home public IP,
  exact firewall rule dumps with LAN ranges, private keys, tokens, session IDs.
- ALWAYS: `100.x.y.z`, `<tailnet-host>`, `*.tailXXX.ts.net`, RFC1918 for LAN
  examples, redacted command output (`$ tailscale ip` → `100.x.y.z`).
- Software versions in posts only when load-bearing; never alongside exploit
  context. No `authorized_keys` contents, no key fingerprints that map to live keys.

Physical / personal (hand-enforced, never automatable — reviewer checklist):

- No home photos, floor plans, device serials, or location finer than Singapore.
- No routines or travel patterns ("always-on while I'm away" stays generic).
- No family, employer, clearance, salary, or health context in technical posts.
- Screenshots: terminal only, cropped to content; no window chrome, no
  notifications, no other tabs, no reflections/metadata (strip EXIF).

## Conventions

- One IR file per diagram; IDs stable and human-readable (`phone`, `tailnet`,
  `laptop-sshd`); domain wording from the post, never invented topology.
- Post fence format (only this; validated by `validate-post.bb` Check 3f):
  ````markdown
  ```archify
  <slug>.archify/<name>.<type>.json
  ```
  ````
  `<type>` ∈ architecture|workflow|sequence|dataflow|lifecycle (from filename
  suffix). IR resolves under `posts/` only — `..` and absolute paths rejected
  by validator AND build.
- Static export filename mirrors D2 cache pattern into `diagrams/`.
- D2 blocks stay untouched until their post's Phase 3 batch; no mixed-format
  posts except the Phase 2 pilot during its own review.
- Every batch: convert → `archify validate --json` → `bb build` →
  spot-check → `validate-links` + `pdpa-scan` + `ip-leak-scan` → commit + push.
  Stop on any red gate. Rollback = `git revert` of that batch.

## Dual-engine decision (2026-10-02) — archify stays canonical

Operator asked whether to migrate all diagrams to
[visual-explainer](https://github.com/nicobailon/visual-explainer).
**Decision: no migration. Run both, with a hard seam.**

Evidence gathered before deciding:

| Finding | Consequence |
|---|---|
| `quick/render.mjs` `renderFlow` emits a CSS card grid plus literal `from → to` spans | VE quick mode is a **report** renderer, not a diagram renderer |
| Full mode is LLM-authored bespoke HTML per run | Non-deterministic, no validator — cannot be gated |
| 587/587 IRs carry `meta.views` (guided views) | The interactive layer archify's 451 KB viewer serves has no VE equivalent |
| 18 sequence + 3 lifecycle IRs use `participants`/`messages`/`states` | No slot in VE's schema — 21 diagrams have no mechanical mapping |
| 535 architecture IRs average 5.7 components / 921 edges | Mechanically convertible, but `layout`/`groups`/`boundaries` drop |
| Post pages embed via `<iframe src="diagrams/*.html?embed=1">`, `llms-full.txt` has zero diagram refs | VE's standalone-HTML output is the same *shape* — no embed rewrite needed, and no SEO regression to fear |
| VE quick output has zero external refs (only a `data:` favicon) | CSP `script-src 'self' 'unsafe-inline'` already satisfied; no vendoring |

Full migration would have cost ~200–400 agent sessions across 587 files
and traded a validated, deterministic, mobile-correct pipeline for an
LLM-authored, unvalidatable, desktop-first one. Running both keeps all
587 IRs and 178 posts untouched.

### The seam

| Concern | Owner |
|---|---|
| Topology (nodes, edges, lanes, messages, states, boundaries, guided views) | **archify, exclusive** |
| Prose layer (tables, risks, evidence, files, steps, callouts, cards) | **visual-explainer** |
| Session work (diff reviews, plan audits, recaps) | **visual-explainer** |

Enforced in three places, all fail-closed:

1. `validate-post.bb` Check 3g — a ` ```ve ` fence whose spec has a
   `flow` section is a validation error
2. `bb ve:render` — refuses the batch and exits 1
3. `bb ve:check` — reports it as a problem

`tests/ve-seam.bb` (14 checks) is wired into `bb test`. **Do not remove
Check 3g** — without it two visual languages fork across the corpus with
no way to tell them apart.

Skills-lock note: `visual-explainer` is installed user-level at
`~/.config/opencode/skills/visual-explainer/` (plural — its README says
`singular, which is wrong for this setup). `bb ve:render` also accepts a
repo-local `skills/visual-explainer/quick/render.mjs` if you prefer to pin
it like archify.

## Progress log

- [x] Phase 0: skill installed (v2.17, zip sha256 `ff40803b…0081`), doctor green
- [x] Phase 1: pipeline live — `process-archify-blocks` in `templates.clj`
  (validate→deliver→extract, ~45KB standalone SVGs), `archify:check`,
  `archify:render`, `ip-leak-scan`, validator Check 3f, publish Steps 1.6–1.7.
  Fixture 10/10, `bb build` + `d2:check` + `validate-links` green.
  NOTE (pre-existing, not Phase 1): `bb build:verify` is red since 2026-09-05
  (`7d1d7ab` unpublished toilet satire / retagged posts after the 09-02
  snapshot). Refresh with `bb build:verify --refresh` only on operator approval.
- [x] Phase 2: pilot post live (`laptop-as-server-tailscale-moshi-opencode`,
  8 IR showcase-clean, threat model fell back to Tier 3 table per stop-rule —
  dense fan-out label clearance could not clear showcase; repo Tier 3 is the
  honest format for it). Velocity measured: 501s wall for 8 diagrams + post +
  all gates + 2 commits + deploy + live verify ≈ 1 min/diagram all-in
  (sequences pass first try; architectures need 2-4 geometry rounds; lifecycle
  single-lane chains misbehave — prefer sequence; dense fan-outs → table).
- [ ] Phase 3: bulk batches — batch 1 DONE (10 smallest posts, 10 D2 blocks
  → 9 archify IR + 1 Tier-1 cards; committed e1693ae, pushed).
  REMAINING: 149 posts / 533 D2 blocks. Order: ascending block count.
  Batch 2 DONE (next 10 single-block posts → 11 IR incl. designing split;
  committed 1db478f, pushed). Learnings: snake-layout f4 edge is ALWAYS
  upward (top/bottom); fan-in crossings fixed by row interleave; isolated
  context nodes go to cards, never invented edges; lifecycle single-lane
  chains misbehave — prefer sequence/workflow.
  Batch 3 DONE (next 10 → 10 IR: 6 template loops, router pairs, NAT
  sequence, kwrite chains, runner workflow; committed bf10b81, pushed).
  Learnings: opposite-direction pair labels collide (drop all but one);
  participant label width fixed by column_fit spread; framework-doc posts
  (making-d2-*) deferred to final docs batch (prose describes D2).
  Batch 4 DONE (next 10 → 10 IR incl. payment sequence, drift workflow,
  verdict workflow; committed 04090e5, pushed). Learnings: NEVER regex-patch
  JSON sides (corrupts neighbors) — use parsed transforms or rewrite files.
  Batch 5 DONE (10 posts → 11 IR: 6 template loops, DNS latency workflow,
  4-stage chain split x2, RSI split, BTC definitions 3-col; committed
  a1a6bbe, pushed). Learnings: workflow cols/phases hard-cap at 6 (drop
  mid-chain nodes, never widen); dense diamond maps need 3 cols + drop one
  outcome branch; question nodes (q1/q2) are removable — answers suffice.
  Batch 6 DONE (12 posts → 12 IR: 2 re-rendered from earlier batch (fan-out,
  layers, gates, phases, governance, concurrency, seal) + 2 prose-arrow
  migrations + 2 tiny-block cleanups; committed 6ad3ed6, pushed).
  Learnings: fan-out to 6 leaves works as workflow lanes (no corridors);
  3-node mapping blocks with 3-line labels → prose arrows (bold node names).
  Batch 7 DONE (5 BSV posts → 5 template loops; committed b00d323, pushed).
  Learnings: identical 5-node loop template reaches ~100% first-pass on
  repeated batches (author once, adjust only labels).
  REMAINING: ~91 posts / ~475 D2 blocks.
  REMAINING: ~106 posts / ~490 D2 blocks.
  REMAINING: 119 posts / 502 D2 blocks.
  REMAINING: 129 posts / 513 D2 blocks.
  REMAINING: 139 posts / 523 D2 blocks.
- [x] Phase 4: D2 retirement — DONE 2026-09-19 (operator order: nurazhar.com no longer uses D2). Removed: `compile-d2-diagram` + `process-d2-blocks` from `templates.clj`, dead `.d2-diagram` CSS, `d2-mobile.css` → `archify-mobile.css`, `bb d2:check` task + `scripts/d2-check.bb`, D2 checks in `validate-post.bb` (replaced with retired-format leftover gate), 8 migration one-shot scripts + 16 `.d2` sources + 11 orphan `.svg` → `legacy/2026-09-19-d2-retirement/`. AGENTS.md + README.md rewritten archify-only. Zero ```d2 fences remain in posts/.
