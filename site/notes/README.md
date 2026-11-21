# docs/ — decision log

Strategy and audit documents for the homepage repo. Each entry shows
the doc, its date, what it covers, and whether it supersedes an
earlier doc. Regenerate this index by hand.

| Doc | Date | Covers | Supersedes |
|---|---|---|---|
| `WEAK-MODEL-WORKFLOW.md` | 2026-08-30 | Weak-model safety rules in long form | — |
| `ARCHIFY-MIGRATION.md` | 2026-09-19 | **Superseded.** archify-only diagrams doctrine; the diagram framework is now Mermaid + Pele | `D2_DIAGRAM_MIGRATION.md` (archived 2026-09-20) |

Archived 2026-09-20 → `legacy/2026-09-20-doc-sweep/`: `D2_DIAGRAM_MIGRATION.md`, `DRAFT-WORKFLOW-ARCHITECTURE.md`, `HOMEPAGE-REVAMP-PROPOSAL-2026-08-29.md`, `MAINTENANCE-2026-08-29.md`, `CAREERBOT-HISTORICAL-AUDIT-2026-08-29.md`, `CAREER-DECISION-ZITADEL-2026-08-29.md`, `CAREER-PUBLIC-FOOTPRINT-AUDIT-2026-08-29.md`.

## Cross-references

- **Agent safety**: `WEAK-MODEL-WORKFLOW` + `AGENTS.md` (canonical).
- **Visual**: `AGENTS.md` diagram framework section (Mermaid + Pele + the
  visual-explainer seam). `ARCHIFY-MIGRATION` is historical only.

## Orphaned (review for deletion)

None as of 2026-09-01. Each doc maps to either an active decision or an
explicitly-preserved historical audit.

## Maintenance

When adding a new doc:
1. Add a row to the table above (date, one-line scope, supersedes link).
2. If it supersedes another doc, mark the older row with `superseded by` in the `Supersedes` column instead.
3. Commit — this index is maintained by hand, not generated.
