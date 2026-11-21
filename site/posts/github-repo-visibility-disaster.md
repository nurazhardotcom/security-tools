Title: How I Accidentally Hid My Entire GitHub — and What It Taught Me About Visibility, Forks, and Irreversible Decisions
Date: 2026-06-19
Tags: github, devops, career, mistakes, mermaid
Description: A detailed post-mortem of the 24-hour window where all my public repos went private — the bad advice I followed, the irreversible GitHub mechanics I didn't understand, and the Mermaid diagrams that explain what actually happened.
---

## The 24 Hours That Broke My GitHub

Yesterday, I made a decision that cost me an entire day of visibility on GitHub. This is the detailed breakdown of what happened, why it happened, and the technical mechanics behind it — with Mermaid diagrams so you can see exactly what went wrong.

---

## Act I: The Bad Advice

I was doing a "GitHub audit" for job hunting. The goal: make my GitHub profile look clean for Singapore cybersecurity hiring managers.

An AI assistant (yes, I got bad advice from another AI — the irony is not lost on me) gave me this table:

| Repository | Called It | Actual Status |
|---|---|---|
| `bitcoin` | "Fork, no contribution" | **Not a fork** — standalone repo |
| `bitcoin-wiki` | "Academic, irrelevant" | **Not a fork** — standalone repo |
| `frontend` | "Fork, abandoned" | **Not a fork** — standalone repo |
| `hermes-agent` | "Fork, not your code" | **Not a fork** — standalone repo |
| `headhunter-agent` | "Fork, AI agent" | **Not a fork** — standalone repo |

**Every single one was labeled "fork." Not one was actually a fork.**

The advice: make all 12 private. "Clean signal: 3–5 relevant projects." "Noise: forks, tutorials, abandoned experiments."

I said yes.

---

## Act II: The Execution

```bash
for r in bitcoin bitcoin-wiki frontend hermes-agent headhunter-agent; do
  gh repo edit nurazhardotcom/$r --visibility private \
    --accept-visibility-change-consequences
done
```

One by one, 12 repos went dark.

---

## Act III: The Reversal

This morning, I realized the advice was wrong. I ran:

```bash
for r in bitcoin bitcoin-wiki frontend hermes-agent headhunter-agent; do
  gh repo edit nurazhardotcom/$r --visibility public \
    --accept-visibility-change-consequences
done
```

All 21 repos are now public again. But the story doesn't end there.

---

## The Technical Deep Dive

### What `gh repo edit --visibility` Actually Does


```mermaid
flowchart TD
  n0["Repo: PUBLIC"]
  n1["Repo: PRIVATE"]
  n2["Repo: PUBLIC"]
  n3["Fork Network: Connected to…"]
  n4["Fork Network: DISCONNECTED"]
  n5["Fork Network: Still DISCON…"]
```

### The Fork Network Problem

Here's the critical thing: **if a repo IS a real fork**, flipping it private severs the parent-child relationship in GitHub's fork network. Flipping it back to public does NOT restore that connection.


```mermaid
flowchart TD
  n0["Downstream Forks<br/><small>other-user/project</small>"]
  n1["Downstream Forks<br/><small>other-user/project</small>"]
  n2["Downstream Forks<br/><small>other-user/project</small>"]
  n3["Your Fork<br/><small>nurazhardotcom/project 🟢 PUBLIC</small>"]
  n4["Your Repo<br/><small>nurazhardotcom/project 🔴 PRIVATE</small>"]
  n5["Your Repo<br/><small>nurazhardotcom/project 🟢 PUBLIC but orphaned</small>"]
  n6["Parent Repo<br/><small>upstream/project</small>"]
  n7["Parent Repo<br/><small>upstream/project</small>"]
  n8["Parent Repo<br/><small>upstream/project</small>"]
```

### But Mine Weren't Forks!

Here's the twist: **my repos were never forks to begin with.**


```mermaid
flowchart TD
  n0["21 repos"]
  n1["12 FORKS → make private"]
  n2["9 ORIGINAL → keep public"]
  n3["21 repos"]
  n4["0 FORKS"]
  n5["21 STANDALONE REPOS"]
```

I verified this via GitHub's own API:

```bash
gh api repos/nurazhardotcom/bitcoin --jq '{fork: .fork, parent: .parent.full_name}'
# {"fork": false, "parent": null}
```

Every single repo returned `fork: false`. The "fork network" problem was irrelevant because there was no fork network to begin with.

---

## The Timeline


```mermaid
flowchart TD
  n0["Day 0, 10 PM<br/><small>Asked AI about cleanup</small>"]
  n1["Day 0, 11 PM<br/><small>git repo edit --visibility private</small>"]
  n2["Day 0, 11:30 PM<br/><small>21 repos → PRIVATE Forks severed</small>"]
  n3["Day 1, 8 AM<br/><small>Noticed repos gone</small>"]
  n4["Day 1, 10 AM<br/><small>Checked API: no forks</small>"]
  n5["Day 1, 11 AM<br/><small>Flipped all → PUBLIC</small>"]
  n6["Day 1, 12 PM<br/><small>Profile restored Forks still orphaned</small>"]
  n0 --> n1
  n1 --> n2
  n2 --> n3
  n3 --> n4
  n4 --> n5
  n5 --> n6
```

---

## What I Learned

### 1. Verify Before You Act

One `gh api` call would have prevented this:

```bash
gh api repos/nurazhardotcom/$repo --jq '.fork'
```

I didn't run it. I took the AI's word for it. That was the root cause.

### 2. Public Repos Don't Hurt Your Resume

The advice said "21 public repos = noise." That's not how hiring works. Hiring managers look at:
- **What you built** (not how many repos)
- **Code quality** (not repo count)
- **Relevant projects** (not whether you have irrelevant ones)

Having 21 repos with 4 pinned is not "noise." It's a portfolio.

### 3. `--accept-visibility-change-consequences` Is a Warning, Not a Formality

GitHub makes you add this flag for a reason. It's not just "I accept." It's "I understand this might break things." I clicked through without reading.

### 4. Visibility Changes Are (Mostly) Reversible — But Not Free


```mermaid
flowchart TD
  n0["Fork Graph"]
  n1["Fork Graph Broken"]
  n2["🔴 Private"]
  n3["🟢 Public"]
  n4["🟢 Public"]
```

For standalone repos (like mine), the flip is fully reversible — no permanent damage. But for real forks, the fork network break is **permanent** even after flipping back.

### 5. AI Advice Is Not Gospel

I got this advice from another AI tool. It was confident, detailed, and **factually wrong**. The lesson: always verify factual claims before acting on them, especially when the action is hard to undo.

---

## The Current State

All 21 repos are **PUBLIC** and staying that way:

```bash
$ gh repo list nurazhardotcom --limit 25 --json name,visibility --jq '.[] | "\(.visibility)\t\(.name)"'

PUBLIC  nurazhar.com
PUBLIC  hermes-agent
PUBLIC  sol-de-tracker
PUBLIC  nurazhardotcom
PUBLIC  lagu-lagu
PUBLIC  frontend
PUBLIC  bsv-clj
PUBLIC  aur-audit
PUBLIC  bitcoin-wiki
PUBLIC  headhunter-agent
PUBLIC  bitcoin
PUBLIC  lithan_smartshop
PUBLIC  lithan_assignments
PUBLIC  lithan-dev-sandbox
```

---

## Key Takeaway

> **Never change repo visibility based on unverified advice.**
>
> One API call. Five seconds. Would have saved 24 hours.

---

*The Mermaid diagrams render on GitHub natively — if you're reading this in a viewer that doesn't support Mermaid, the source is in the [blog repo](https://gitlab.com/nurazhar/homepage).*
