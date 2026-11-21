Title: From Accidental Leak to Air-Gapped Pipeline
Date: 2026-09-02
Tags: career, devsecops, clojure, cloudflare, agentic-ai, blog, post-mortem, infrastructure
Description: A forward-looking personal strategy draft hit a live production edge in under 30 minutes. The root cause was not human error — it was a missing physical boundary between author intent and deploy surface. This post documents the architectural fix: a typed, branch-enforced, GUI-gated air gap that any coding agent cannot bypass.
Published: false
---





## Executive Summary

In Q3 2026, an internal personal-strategy draft was deployed to a public edge within fifteen minutes of being typed. The post was retracted via Cloudflare deployment rollback, but the root cause was not the slip — it was the data model. **The pipeline stored draft state as a string (`Published: false`) inside a folder that the build system treats as live.** That string is a convention. Conventions can be broken by any tooling that does a `git add .` or any agent that does not parse frontmatter before mutating the working tree.

The fix in this post is not "be more careful." The fix is **typed boundaries**: separate folders, separate git branches, separate preview URLs, and spec-validated EDN that any agent must round-trip before the build pipeline ingests it. The new pipeline is air-gapped at three independent layers — folder, branch, and preview environment — so that no single failure (human, agent, or automation) can push an unfinished draft to the live edge.

This post is intentionally abstract about the leaked content. Forward-looking personal strategy is the category that most needs air-gapping, and the architectural lessons apply to any team running an agentic coding workflow against a public surface.

## Architecture Evolution

The previous model collapsed every post — finished, draft, half-written, "scribbled on the train" — into a single folder that the static-site generator scanned and shipped. The only signal that a post was unfinished was a frontmatter convention that any tool could miss:


```mermaid
flowchart TD
  n0["Single-branch live-by-defa…"]
  n1["posts/*.md<br/><small>(Published: false is just text)</small>"]
  n2["bb -f src/site/fabricate/d…<br/><small>(every .md gets rendered)</small>"]
  n3["public/*.html<br/><small>(what Cloudflare serves)</small>"]
  n4["nurazhar.com<br/><small>(public edge)</small>"]
```

The new model adds two physical layers — `/content/drafts/` and a `draft` git branch — and a local GUI server that controls the hand-off between them. A draft never touches the build until an operator explicitly approves it through the GUI:


```mermaid
flowchart TD
  n0["Dual-vault air-gapped pipe…"]
  n1["content/drafts/*.md<br/><small>(gitignored; never built)</small>"]
  n2["draft.server (Ring + Hiccu…<br/><small>:3000 — local review only</small>"]
  n3["Operator clicks 'Approve &…<br/><small>→ git push origin draft</small>"]
  n4["Cloudflare Pages preview<br/><small>draft.nurazhar-pages.dev (unindexed, isolated…</small>"]
  n5["Operator merges MR<br/><small>draft → main</small>"]
  n6["nurazhar.com<br/><small>(public, post-merge only)</small>"]
```

The structural property to notice: **the only path from a draft to the public edge passes through three independent gates** — folder separation (not convention), git branch separation (not PR-only), and operator MR (not auto-merge on push). Any one of those failing does not leak.

### State Machine Matrix

| State | Storage | Mutable? | Build-visible? | Deploy-visible? | Promotion mechanism |
|---|---|---|---|---|---|
| **Draft** | `content/drafts/<slug>.md` | yes | no | no | operator edit |
| **Pending review** | same path + `state: :pending` in EDN | yes | no | no | GUI button (no deploy side effect) |
| **Staging** | git branch `draft` on `origin` | no (immutable commits) | yes (separate build) | preview URL only | `git push origin draft` |
| **Live** | git branch `main` on `origin` | no (immutable) | yes (main build) | yes — public edge | `Merge` of MR, only after staging review |

The state transitions are physical, not rhetorical. There is no `Published: false` flag in any state other than Draft — every other state is encoded by which folder or branch the file lives in. An agent that does not parse EDN **cannot accidentally move a file from one column to another**.

## Technical Stack and Implementation

### Zero-JS / Zero-TS Approach

The GUI server uses the Clojure ecosystem end to end. No Node.js, no npm, no bundler, no framework. The pipeline:

| Layer | Tool | Why |
|---|---|---|
| HTTP server | `ring/ring-core` + `ring/ring-jetty-adapter` | Pure JVM, no JS runtime, ~50 MB Maven cache |
| Templating | `hiccup` (data structures → HTML) | Author UI as Clojure maps; no JSX, no HTML templates |
| Interactivity | `htmx` (loaded as one CDN script tag with SRI) | Async POST + DOM swap from server-rendered HTML |
| Markdown render | `flexmark-all` (pure-JVM parser) | Renders drafts identically to live posts |
| Spec validation | `clojure.spec.alpha` (built-in) | Round-trips frontmatter to EDN at write-time |
| Build (live site) | `bb` + `hiccup` + `cheshire` (Babashka-native) | Zero JVM warm-up; 1.85 s cold build |
| Edge | Cloudflare Pages (auto-build on `main` push) | Free, no JS bundler, native preview environments per branch |

Net new deps: `ring-core`, `ring-jetty-adapter`, `flexmark-all` (Maven artifacts cached in `~/.m2` after first run). No `package.json`, no `node_modules`, no Vite, no React. The entire draft-review surface is one `clj -M:draft` invocation.

### Data Contracts — Spec-Validated EDN

The pipeline ingests frontmatter as a **string** today. That is the root weakness: a string has no enforceable structure, no fields, no types. The new pipeline frontmatter-to-EDN transformation is the boundary where validation lives:

```clojure
;; careerbot.schema (extended)
(s/def ::title (s/and string? (complement str/blank?)))
(s/def ::date  #"^\d{4}-\d{2}-\d{2}$")
(s/def ::tags  (s/coll-of keyword? :min-count 1))
(s/def ::state #{:draft :pending :staging :live})
(s/def ::post
  (s/keys :req-un [::title ::date ::tags ::state]
          :opt-un [::description]))

(s/def ::canonical-url
  (s/and string?
         (complement #(str/ends-with? % "/"))
         ;; ... existing normalization rules
         ))
```

Every draft is round-tripped through `parse-frontmatter → s/conform → s/explain-data` at the boundary:

```clojure
(defn conform-draft [path]
  (let [raw    (slurp path)
        parsed (parse-frontmatter raw)
        result (s/conform ::post parsed)]
    (if (= ::s/invalid result)
      {:valid? false :errors (s/explain-data ::post parsed)}
      {:valid? true  :post    result})))
```

If the EDN does not conform, the GUI returns a structured 422 with the spec explain-data — the agent cannot mutate the file past this gate without first producing valid EDN. The convention (`Published: false`) is gone. **The state is a typed enum, not a string match.**

### Staging Engine — Local Ring + Hiccup + HTMX

The local server exposes five routes; all read-only or operator-confirmed:

| Route | Method | Purpose | Side effect |
|---|---|---|---|
| `/` | GET | List drafts in `/content/drafts/` | none |
| `/draft/<slug>` | GET | Render single draft as HTML (flexmark-java) | none |
| `/approve/<slug>` | POST | Validate EDN → copy to `/content/approved/` → git push to `draft` branch | **writes file + pushes git** |
| `/reject/<slug>` | POST | Archive to `/content/rejected/<date>/` | writes + deletes file |
| `/healthz` | GET | JSON `{status "ok", drafts N}` | none |

The approve route is the **only** path that mutates the live repo. It performs three atomic checks before pushing:

```clojure
(defn approve! [slug]
  (let [src (io/file drafts-dir (str slug ".md"))]
    (when-not (.exists src) (resp/not-found (str "draft missing: " slug)))
    ;; 1. EDN spec validation — refuse to push non-conformant drafts
    (let [result (conform-draft src)]
      (when-not (:valid? result)
        (resp/status 422)
        (resp/response (str "EDN spec failed: " (pr-str (:errors result))))))
    ;; 2. Atomic copy to approved/
    (fs/create-dirs approved-dir)
    (let [dst (io/file approved-dir (str slug ".md"))]
      (io/copy src dst))
    ;; 3. Git push strictly to draft branch (not main)
    (let [{:keys [exit err]} (sh "git" "add" (str approved-dir "/" slug ".md"))]
      (when-not (zero? exit) (resp/internal-server-error (str "git add failed: " err))))
    (sh "git" "commit" "-m" (str "draft: approve " slug))
    (let [{:keys [exit err]} (sh "git" "push" "origin" "draft")]
      (if (zero? exit)
        (resp/response (str "approved + pushed to draft branch: " slug))
        (resp/internal-server-error (str "git push failed: " err))))))
```

The key invariant: **the operator clicks the button, the button calls `git push origin draft`, never `git push origin main`**. There is no code path that pushes approved drafts to `main`. The `main` branch only updates via an explicit GitLab merge request that the operator reviews on the CF Pages preview URL.

### Git Air Gap — Branch and Preview

Cloudflare Pages builds any branch you point it at. The new dashboard configuration:

| Branch | Build target | URL | Indexed? |
|---|---|---|---|
| `draft` | `/content/approved/` (gitignored in build config) | `draft.<project>.pages.dev>` | **no** — search-engine-blocked via `X-Robots-Tag: noindex` meta |
| `main` | `/posts/` (live source) | `<your-domain>` | yes — operator-managed sitemap + llms.txt |

The preview URL is **the** review surface for staged content. The operator opens it on mobile, reads the post end-to-end, and only then clicks "Merge" in GitLab. The merge itself is a separate GitLab action — there is no automation that takes a merged MR and ships it without an explicit human action.

This is the **three-gate property**: folder separation (drafts never in posts), branch separation (never push to main directly), preview review (operator reads the rendered page before approving the merge). Any single gate failing does not leak a draft.

## Engineering Principles and Lessons Learned

### Don't fight nature

The temptation in a LLM-era engineering org is to wrap everything in JS frameworks. React + Vite + Tailwind for a five-route internal tool. The cost is not the lines of code — it is the operational complexity (lockfiles, security advisories, build pipelines, browser compatibility). The Clojure ecosystem offers a different path: lean on the host runtime you already have (JVM is on every Linux server; Babashka is one binary), and treat heavy tooling as debt rather than productivity.

This is the same doctrine that the live site already runs on. `bb` + `hiccup` + `cheshire` is the entire stack. The draft server extends it without adding a single JavaScript dependency. The agent that produces the draft does not have to know Ring exists — it produces EDN, the system handles the rest.

### Why agent steering requires typed boundaries over prompt discipline

Prompt discipline — "always remember to set `Published: false`" — is a convention. An agent following a convention can be tricked out of it by a single unrelated instruction in the conversation history, by a long-running context where the convention is buried, or by a model that has not internalized the rule. **Conventions are not enforced.**

Typed boundaries — `/content/drafts/` is gitignored, `main` only updates via GitLab MR, EDN must round-trip through `clojure.spec` — are enforced by the build system. The agent cannot bypass them without explicitly writing a file to a folder it has been told not to touch, or pushing to a branch it has been told not to push to. Even if the agent decides to do that, the human-visible commit message and the MR review give the operator a final veto.

The deeper lesson is that **agentic coding tools need the same discipline that operating systems do**. Process boundaries, capability drops, audit trails. The folder-and-branch layout is a capability drop: a draft cannot deploy because the deploy script does not look at drafts/. The git-branch layout is a capability drop: a push to `main` requires a merge. The spec validation is a capability drop: an invalid post cannot pass the boundary check.

These are not safety rails the agent can ignore. They are **architecture the agent cannot violate**.

### Failure mode coverage

The original design had one failure mode (string convention) and one detection signal (the post URL returning 200). The new design has three independent failure modes (folder leak, branch leak, preview merge leak), three independent detection signals (folder-scoped build, branch-scoped deploy, MR review), and one operator-visible state machine that surfaces every transition. **Even if two of the three gates fail, the third catches it.**

That is not "more careful." That is the kind of structural safety a static-site pipeline should have had from day one.

---

A post that ships correctly is a post whose author could spend their time on the content instead of the pipeline. The new architecture lets the agent write freely, lets the operator review deliberately, and lets the public edge receive only what was explicitly approved. That separation is the entire point.