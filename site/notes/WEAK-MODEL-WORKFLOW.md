# Weak-model-safe workflow

This repository is designed so a free or weaker coding model can help without
being trusted with unrestricted authority.

## Default rule

**Read and propose freely. Write only inside an explicit allowlist. Commit and
push only after Nur Azhar explicitly approves.**

## Before asking a model to edit

1. Give it one narrow intent.
2. Give it the allowed file paths.
3. Require verification commands.
4. Tell it not to delete, commit, push, publish, or send anything.

Before and after a patch, run:

```bash
lisp/bin/site doctor
```

The command is the repo health gate (PII leakage, live-drift, posts
frontmatter). It does not enforce an allowlist — scope control is procedural:
one narrow intent plus allowed paths (above), verified with `git status` plus
human diff review before every commit.

Install the optional local pre-commit safety net:

```bash
cp scripts/git-hooks/pre-commit .git/hooks/pre-commit
chmod +x .git/hooks/pre-commit
```

The hook runs `lisp/bin/site doctor` plus content scans (guard-content,
detect-secrets, PDPA, .env guard) before commits. It does not enforce an
allowlist.

The pre-push hook runs only the sub-second `lisp/bin/site doctor`; the full
`lisp/bin/site check` is run by hand before a commit, because a minutes-long
hook trains `--no-verify`.

## Permission levels

| Level | Allowed |
|---|---|
| proposal-only | Read, search, explain, run tests/build |
| scoped-patch | Edit allowlisted paths; tests/build required |
| maintainer | Still allowlisted; PDPA scan and human approval required |

The default is `proposal-only`. External benchmark scores, including Artificial
Analysis, are informational only. They never grant repository trust.

## Protected surfaces

Do not edit these without explicit task relevance and human review:

- `AGENTS.md`
- `_redirects` (live URL equity — per-post loops archive here, never deleted)
- `lisp/` (the SBCL build and gates; frozen by the SYSTEM IMMUTABILITY RULE)

Personal data stores were extracted from this repo to
`~/Documents/Work/90-archive/` on 2026-09-28 — there is nothing to edit here.

Never delete with `rm` or `rm -rf` (banned for agents — incident 2026-09-19).
Anything removed goes to Linux trash via `gio trash <path>` (restorable at
`trash:/`).

## Gate limitation

`lisp/bin/site doctor` checks the working tree when it runs. It cannot prevent
a tool from writing between checks, and it does not grant permission to commit
or push.
Keep weak models in an isolated worktree where possible and run the gate again
immediately before review.

## Completion rule

A model must report:

- files changed;
- commands actually run;
- exact output/result;
- remaining `OPEN` or `BLOCKED` items.

If verification fails, the task is **BLOCKED**, not complete.
