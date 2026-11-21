---
name: pdpa-sg-clj
description: >-
  Singapore PDPA compliance-as-code toolkit for AI agents and applications.
  Ships an 11-obligation checklist, NRIC Mod-11 static scanner, PII redactor,
  and six policy templates. Use when asked to audit a project for Singapore
  PDPA compliance, scan for NRIC/FIN/phone/email PII, redact personal data,
  generate a privacy policy or DPO contact page, or tick a PDPA checklist
  before deploying in Singapore.
---

# pdpa-sg-clj — Singapore PDPA Compliance-as-Code Toolkit

Zero-dependency Clojure/Babashka toolkit covering the 11 Singapore PDPA
obligations: static analysis, PII redaction, checklist tracking, and policy
templates. Used in production to audit all 200+ posts on nurazhar.com.
Rule version stamp: Singapore PDPA as of 2026-06-21.

## What it ships

| Piece | What it does |
|-------|--------------|
| `CHECKLIST.md` | The master 11-obligation PDPA checklist |
| Scanner (`bb scan`) | Ripgrep-backed PII / secret / NRIC detection (Mod-11 checksum verified) |
| Redactor (`bb redact`) | In-place NRIC/phone/email redaction with `.redact.bak` backup |
| Checklist tracker (`bb checklist`) | Reads CHECKLIST.md, prints obligation satisfaction status |
| Audit (`bb audit`) | Combined scan + checklist + report → `audit.json` + `audit.md` |
| 6 policy templates | Privacy policy, DPO contact, consent form, data-breach response, transfer agreement, DPIA |

## Prerequisites

Babashka ≥ 1.4, Clojure CLI ≥ 1.12 (for tests), ripgrep (scanner backend).

## Installation

```bash
npx skills add https://nurazhar.com/skills/pdpa-sg-clj/SKILL.md
```

Or clone and run directly:

```bash
git clone https://github.com/nurazhardotcom/pdpa-sg-clj.git
cd pdpa-sg-clj
bb about     # version + PDPA rule stamp
```

## Real CLI usage

```bash
# Scan a directory for PII/secrets (exit 0 = clean)
bb scan examples/minimal_project

# Machine-readable scan output
bb scan . --json

# Redact NRIC/phone/email in-place (keeps .redact.bak backup)
bb redact src/users.clj

# Print the 11-obligation checklist status
bb checklist

# Full audit: scan + checklist + report into audit.json / audit.md
bb audit ../your-project

# Scaffold checklist + 6 policy templates into a project
bb init ./your-project/

# Generate a public DPO contact page
bb dpo "Name" dpo@example.com
```

## Programmatic API (Clojure)

```clojure
(require '[pdpa.core :as pdpa])

(pdpa/redact "S1234567A called +65 9123 4567")
;; => "[REDACTED_NRIC] called [REDACTED_PHONE]"

(pdpa/checklist-status) ;; => {:consent {:status "PENDING" :evidence []} ...}

(pdpa/scan "./" {:json true})
;; => {:findings [...] :severity-counts {:critical 0 :high 0 ...}}

(pdpa/audit "./" {:pretty false})
;; => {:timestamp "..." :compliant? true :gaps [...] :actions [...]}
```

## Verification checklist

- [ ] Use real commands (`bb scan/redact/audit/checklist/init/dpo`) — never invent flags
- [ ] NRIC detection requires Mod-11 checksum pass; `@example.*` emails ignored
- [ ] Scanner exit code 0 = clean, `--json` for machine-parseable output
- [ ] Key runtime rules: Safe NRIC rule (collection ends 31 Dec 2026), §26 transfer limitation, 3-day breach notification, mandatory DPO

## Reference

- Repo: https://github.com/nurazhardotcom/pdpa-sg-clj
- Architecture deep-dive: https://nurazhar.com/pdpa-sg-clj-architecture.html
- Full-blog audit methodology: https://nurazhar.com/pdpa-audit-202-blog-posts.html