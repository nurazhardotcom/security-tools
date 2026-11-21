# security-tools

Twelve deterministic security automation assistants, implemented entirely in
Common Lisp and built for SBCL. The system targets IAM and PAM professionals:
identity lifecycle, federation, proof and credential boundaries, secret leases,
mesh access policy, just-in-time privilege, privileged sessions, access reviews,
vulnerability priority, finding triage, policy tickets, and role matching.

The system has no third-party library dependencies: ASDF and UIOP come with
SBCL. It runs locally, performs no network calls, emits no telemetry, and does
not require Quicklisp or a non-Lisp runtime.

Release notes and migration history are recorded in [CHANGELOG.md](CHANGELOG.md).

## One repository, one command registry

Every analyzer is declared once, in `src/registry.lisp`: its name, category,
arguments, bundled sample input, output kind, and one-line summary. The CLI
dispatch, the help text, the `commands` report, the `demo` runner, the CI
exercise loop, and the tests in `test/coherence-test.lisp` all read that table,
so a command cannot exist in one place and be missing from another. The suite
fails if the registry, the ASDF component list, `data/`, `README.md`, the
workflow file, or the system version disagree.

Current release: **2.2.0**.

## Invocation index

Every command takes its input paths from the repository root; an optional last
argument writes a file instead of standard output.

| Invocation | Purpose |
|---|---|
| `security-tools identities <in.csv> [out.csv]` | Identity lifecycle, ownership, dormancy, and MFA audit |
| `security-tools federation <in.csv> [out.csv]` | SSO/OIDC/SAML trust, signing, domain, and MFA boundary audit |
| `security-tools proofs <in.csv> [out.csv]` | Privacy-credential issuer, holder, audience, and replay audit |
| `security-tools secrets <in.csv> [out.csv]` | Secret ownership, rotation, use, and lease-bound audit |
| `security-tools tailnet <in.csv> [out.csv]` | Mesh identity and source/destination/port ACL boundary audit |
| `security-tools pam <in.csv> [out.csv]` | Just-in-time privilege, approval, expiry, and session audit |
| `security-tools prioritize <in.csv> [out.csv]` | Weighted vulnerability remediation prioritization |
| `security-tools triage <in.csv> [out.csv]` | Ordered security finding triage |
| `security-tools classify <in.csv> [out.csv]` | Privileged-access request classification |
| `security-tools tickets <in.csv> [out.csv]` | Policy-to-ticket generation with acceptance criteria |
| `security-tools match <roles.csv> <jobs.csv> [out.csv]` | Role matching with ranked alternatives |
| `security-tools summarize <in.csv> [flags.csv]` | Access review rollups and flag rows |

The same table is machine-readable: `security-tools commands` emits it as CSV
with the arity, sample input, and output kind of every entry.

## Sovereignty invariant

Sovereignty here means autonomy over time, location, and decision rights. Every
tool can be run by the operator, offline, against CSV data the operator controls.
The same input produces the same ordered report. Policy reasons, risk levels, and
recommended actions are visible evidence rather than opaque remote decisions.

The invariant is enforced by five properties:

- **Local execution:** SBCL, ASDF, and UIOP only; no auxiliary language
  runtime, daemon, or hosted analyzer is needed.
- **Explicit boundaries:** identity source, federation domain, credential
  issuer/holder/audience, secret owner/consumer, ACL source/destination, and PAM
  principal/target/approver are first-class inputs.
- **Bounded privilege:** credential expiry, secret leases, ACL expiry, JIT
  duration, and PAM expiry are checked against fixed, documented thresholds.
- **Evidence and reversibility:** findings are deterministic and explainable;
  the operator can retain, reject, or revise any recommendation.
- **No secret values:** `secrets` accepts metadata only. Never place plaintext
  secret material in the CSV.

## Requirements

- SBCL with ASDF 3 and UIOP
- A UTF-8 locale is recommended for data containing non-ASCII text

No Quicklisp setup or separate package installation is needed.

## Quickstart

Run the commands from the repository root:

```sh
sbcl --script run.lisp help
sbcl --script run.lisp identities data/identities.csv
sbcl --script run.lisp federation data/federation.csv
sbcl --script run.lisp proofs data/credentials.csv
sbcl --script run.lisp secrets data/secrets.csv
sbcl --script run.lisp tailnet data/tailnet.csv
sbcl --script run.lisp pam data/pam.csv
sbcl --script run.lisp prioritize data/vulns.csv
sbcl --script run.lisp triage data/findings.csv
sbcl --script run.lisp classify data/requests.csv
sbcl --script run.lisp tickets data/policies.csv
sbcl --script run.lisp match data/roles.csv data/jobs.csv
sbcl --script run.lisp summarize data/access_reviews.csv
sbcl --script run.lisp version
sbcl --script run.lisp commands
sbcl --script run.lisp demo /tmp/security-tools-demo
```

Every command writes CSV to standard output. Supply the optional output path to
write a file instead:

```sh
sbcl --script run.lisp identities data/identities.csv identities-report.csv
sbcl --script run.lisp pam data/pam.csv pam-report.csv
sbcl --script run.lisp summarize data/access_reviews.csv flags.csv
```

`summarize` writes a deterministic EDN report to standard output. Its optional
path receives a CSV containing duplicate, orphaned, unused, and usage-unknown
access rows. `match` takes two inputs before its optional output path.

### Meta commands

| Command | Behavior |
|---|---|
| `help` | Prints the registry-rendered usage text. Aliases: `--help`, `-h`. |
| `version` | Prints the toolkit version and the SBCL runtime. Aliases: `--version`, `-V`. |
| `commands` | Prints the registry as CSV: `name, category, kind, arity, usage, inputs, output, summary`. |
| `demo <output-dir>` | Runs all twelve analyzers against their bundled samples and writes one report each. |

The toolkit version is declared once, in `src/registry.lisp`; the ASDF system
version, `README.md`, and `CHANGELOG.md` are checked against it by the tests.

Fields containing commas, double quotes, or newlines are quoted according to
RFC 4180. CRLF input, escaped quotes, embedded newlines, blank lines, and
lenient parsing behavior are supported. Column order is stable. Equal vulnerability
scores retain input order; equal role scores are ordered by `role_id`.

## IAM/PAM analyzers

All six IAM/PAM analyzers preserve every input column and append
`risk_level`, `action`, and `reason`. `risk_level` is one of
`none`, `low`, `medium`, `high`, or `critical`. The action mapping is stable:

| Risk | Action |
|---|---|
| critical | `remediate-now` |
| high | `remediate` |
| medium | `review` |
| low | `monitor` |
| none | `none` |

Evidence reasons are joined with `; ` in deterministic rule order. Numeric
fields accept finite decimal strings. Blank or invalid numeric evidence is
handled conservatively and receives an explicit unknown/invalid reason.

### `identities` — identity lifecycle and MFA

Input: `identity_id, display_name, kind, status, mfa, privileged, owner,
last_active_days, credential_age_days, source`

Checks active and inactive identities, duplicate identifiers, accountable
ownership, authoritative source, human/service MFA or workload attestation,
dormancy, and credential age. Privileged active identities without MFA are
critical; missing owners/sources and duplicate IDs are high. Active identities
inactive for 91–180 days (medium) or more than 180 days (high), and credentials
older than 180 or 365 days, are flagged. Inactive identities receive a
revocation-evidence review; inactive privileged identities are medium risk.

### `federation` — SSO/OIDC/SAML trust boundaries

Input: `connection_id, name, protocol, domains, mfa, enforced, signing,
certificate_days, break_glass, status, last_tested_days, owner`

Checks signing algorithms, certificate validity, MFA, enforced routing,
break-glass paths, domain ownership, duplicate routing-domain claims, validation
recency, and ownership. Missing/SHA-1 signing is critical. Missing MFA, missing
or wildcard domains, duplicate domains, an unenforced connection, and a recently
expired certificate are high. A SAML certificate with unknown validity is high;
a certificate expiring within 30 days and a connection untested for 91–180 days
are medium. Validation older than 180 days is high. Inactive connections receive
a low-risk trust-revocation review.

### `proofs` — privacy-credential proof and metadata boundaries

Input: `credential_id, holder, issuer, credential_type, proof, bound_key,
audience, issued_days, expires_in_days, status, replay_protection`

Checks issuer trust roots, holder binding, proof presence, audience scope, replay
protection, credential age, expiry, revocation, and identifier collisions.
Missing issuer is critical. Missing identifier/holder, missing holder key,
missing replay protection, and active-but-expired credentials are high. Missing
proof is critical. Missing credential type, unbounded/unknown audience, unknown
expiry, expiry within 10 days, lifetime over 365 days, or issuance older than
365 days is medium. Revoked credentials receive a low-risk verifier-revocation review.

### `secrets` — ownership, rotation, and leases

Input: `secret_id, name, scope, environment, owner, kind, age_days,
rotated_days, last_used_days, lease_hours, consumers, status`

Checks duplicate IDs, compromised/leaked status, ownership, consumers, scope
boundary, rotation, use recency, inventory age, and lease bounds. This CSV holds
metadata only, never secret values.

- Static secrets: missing rotation evidence is high; more than 365 days is
  critical; more than 90 days is high; more than 30 days in production is
  medium.
- Dynamic secrets: missing/invalid lease is critical; leases over 24 hours are
  high; leases of 8 hours or less receive a low-risk bounded-lease note.
- Certificates: unknown validity is high, expired is high, and 30 days or less
  remaining is medium.
- Secrets unused over 180 days are high; 91–180 days or unknown use are medium.
  Missing owner, consumers, or scope is high. Inactive secrets receive a
  low-risk consumer-revocation review.

### `tailnet` — mesh identity and ACL boundaries

Input: `grant_id, src, dst, acl_action, ports, users, tags, mfa,
expires_days, owner, justification, status`

`acl_action` is `accept`, `allow`, or `deny`; the appended `action` is the
remediation action. Checks any-to-any reachability, wildcard selectors, all-port
access, privileged service ports, subject/tag boundaries, MFA, expiry, ownership,
and justification. For accepted grants, wildcard source or destination and
all-ports are high; both source and destination wildcard is critical. An
administrative/data port without MFA is critical. Missing MFA, missing identity
or tag subjects, wildcard subjects, missing owner, and zero/negative remaining
expiry are high. Missing/over-180-day expiry, missing/short justification, and
unknown actions are medium. Deny rules have no reachability risk unless their
identifier, action, or status is invalid. Administrative/data ports receive a
low-risk exposure note.

### `pam` — just-in-time privilege and session evidence

Input: `request_id, principal, target, protocol, privilege, approver,
requested_hours, approved_hours, expires_in_hours, mfa, session_recorded,
status, ticket, justification`

Checks identifier collisions, principal/target/approver presence, wildcard
targets, ticket and justification evidence, requested/approved duration bounds,
approval escalation, expiry, MFA, session recording, concurrent grants, and
closure. Privileged grants without MFA are critical. Missing approver, no
ticket/justification, missing/negative expiry, approved duration over requested,
durations over 24 hours, and unrecorded privileged sessions are high. Durations
over 8 hours, expiry within 2 hours, partial or insufficient justification, and
unknown/non-recorded nonprivileged sessions are medium. Concurrent principal/
target grants are high. Closed grants receive a low-risk revocation review.

## Generic security analyzers

| Command | Input columns | Behavior and appended/output columns |
|---|---|---|
| `prioritize` | `cve, cvss, severity, exploit_poc, asset_criticality, exposure` | Weighted 0–10 score and descending sort; appends `score, priority, due_in_days, rationale`. |
| `triage` | `finding_id, title, severity, cvss, asset_criticality, status, age_days` | Ordered finding rules; appends `action, priority, due_hours, reason`. |
| `classify` | `request_id, requester, role, privilege, justification, duration_days, emergency, approver` | Duration, justification, and privilege rules; appends `decision, risk_level, reason`. |
| `tickets` | `policy_id, title, control, description, owner, risk_level, source` | Adds ticket identifiers, multiline acceptance criteria, priority, due days, and assignee. |
| `match` | Roles: `role_id, role_title, keywords`; jobs: `user, title, dept` | Deterministic token overlap; appends `best_role, score, confidence, matched_keywords, alternatives`. |
| `summarize` | `user, system, permission, owner, last_used_days, status` | Reports counts, system/owner rollups, duplicate grants, unowned access, >90-day unused access, and unknown usage. |

The sample CSV files under `data/` demonstrate every contract and are used by
the tests. Transformation functions are side-effect free; file I/O is isolated
to the CLI boundary.

## Reference benchmarks

The IAM/PAM rule design was informed by these capability and threat boundaries,
without importing any code, service, runtime, or network dependency:

- [ZITADEL](https://github.com/zitadel/zitadel): OIDC/OAuth2/SCIM identity
  sources, MFA, federation, and domain-routing boundaries.
- [authentik](https://github.com/goauthentik/authentik): authentication flows,
  access-policy enforcement, MFA, and break-glass path review.
- [Nym](https://github.com/nymtech/nym): issuer/holder/audience separation,
  privacy credentials, replay protection, and metadata boundaries.
- [Infisical](https://github.com/infisical/infisical): secret ownership,
  rotation, consumers, dynamic secrets, and bounded PAM leases.
- [Tailscale](https://github.com/tailscale/tailscale): user/tag identities,
  source/destination/port ACL boundaries, MFA, and grant expiry.
- [Teleport](https://github.com/gravitational/teleport): JIT privileged access,
  approval scope, short-lived credential expiry, and recorded sessions.

These references guide checks and sample contracts only. All implementation is
in Common Lisp on SBCL.

## Standalone executable

Build a self-contained SBCL executable, then put `bin` on `PATH` or invoke it
directly:

```sh
sbcl --noinform --non-interactive --load build.lisp
bin/security-tools help
bin/security-tools pam data/pam.csv
```

The saved executable starts without ASDF or a source checkout. Build output under
`bin/` is not committed. Re-run the build after modifying source files. Invalid
commands, missing arguments, and file errors return a nonzero exit status; help,
`--help`, and `-h` print usage.

## Tests and CI

The native Common Lisp tests use a small included test runner, not an external
test framework:

```sh
sbcl --script test/run-tests.lisp
```

A successful run exits with status 0. Unit and integration tests cover CSV
quoting, every generic and IAM/PAM analyzer, sample-data expectations, boundary
thresholds, deterministic ordering, identifier collisions, and output columns.
`test/coherence-test.lisp` additionally enforces the monorepo contract: every
registry entry is complete and dispatchable, every declared sample exists and
no orphan sample is left, the ASDF component list equals the files on disk,
the README documents every command and module, the CHANGELOG records the
running version, the workflow invokes only registered commands, and no foreign
runtime scaffolding or reference remains.

CI runs the suite, builds the executable, exercises every registered analyzer
through `demo` with the sample data, verifies multiline CSV round trips, checks
language metadata, and rejects stale non-Lisp implementation files or README
runtime references.

ASDF test-system usage:

```sh
sbcl --noinform --non-interactive \
  --eval '(require :asdf)' \
  --eval '(asdf:load-asd (merge-pathnames "security-tools.asd" (uiop:getcwd)))' \
  --eval '(asdf:load-system "security-tools")' \
  --eval '(asdf:test-system "security-tools")'
```

## ASDF and library usage

Another ASDF project can declare `:depends-on ("security-tools")` when the
checkout is in ASDF's source registry. `security.core` handles CSV and ordered
rows; `security.iam` holds shared fail-closed audit evidence helpers;
`security.registry` holds the command table described above. Analyzers
live in `security.prioritizer`, `security.summarizer`, `security.triage`,
`security.classifier`, `security.tickets`, `security.matcher`,
`security.identity`, `security.federation`, `security.proofs`,
`security.secrets`, `security.tailnet`, and `security.pam`.

Use `security.core:read-csv-file` to read input,
`security.core:row-get` to inspect a row, and `security.core:maps->csv` to
serialize results. A minimal library call:

```lisp
(let ((grants (security.core:read-csv-file "data/pam.csv")))
  (security.pam:audit-pam grants))
```

## Layout and design

```text
src/
  packages.lisp       Package boundaries
  core.lisp           Ordered rows, CSV, numeric and string helpers
  iam-core.lisp       Shared fail-closed IAM/PAM evidence helpers
  identity.lisp       Identity lifecycle and MFA audit
  federation.lisp     SSO/OIDC/SAML boundary audit
  proofs.lisp         Privacy-credential proof audit
  secrets.lisp        Secret rotation and lease audit
  tailnet.lisp        Mesh identity and ACL audit
  pam.lisp            JIT privilege and session-evidence audit
  prioritizer.lisp    Weighted vulnerability prioritization
  summarizer.lisp     Access rollups and deterministic EDN output
  triage.lisp         Ordered finding triage rules
  classifier.lisp     Privileged-access request classification
  tickets.lisp        Policy ticket templates
  matcher.lisp        Role matching with ranked alternatives
  registry.lisp       Command registry: the single source of truth
  cli.lisp            I/O, exit codes, and argument handling
test/
  framework.lisp       Native test runner and shared assertions
  tools-test.lisp      CSV handling and generic analyzer behavior
  iam-test.lisp        IAM/PAM analyzer behavior and risk thresholds
  coherence-test.lisp  Registry, documentation, workflow, and module agreement
  site-test.lisp       Published-tree contract: shell, links, Pages files
  run-tests.lisp       Test entry point used by CI
data/                 Sample CSV inputs for all twelve commands
run.lisp              Development CLI entry point
build.lisp            Standalone executable builder
security-tools.asd    Main and test ASDF systems
```

Transformation functions are side-effect free. File I/O is separate, CLI usage
is handled in one place, rows preserve insertion order, and every report has
stable key ordering. Exact CSV end-of-input behavior, tied rounding, identifier
collisions, and policy boundaries are covered by tests rather than left to
implementation defaults.

---

## The site in the same repository

nurazhar.com is built here too: one SBCL process, no other runtime on the
build path. `bin/site build` renders `site/posts/*.md` into `docs/`, which
GitHub Pages serves at nurazhar.com.

```sh
bin/site build     # posts -> docs/ (no node, no pandoc, no network)
bin/site check     # nine gates: links, dates, neutral, IP leak, PDPA, spelling
bin/site doctor    # repository health
```

| Path | Role |
|---|---|
| `site/src/` | the generator: `matcher.lisp` (regular expressions), `json.lisp`, `markdown.lisp` (Markdown writer plus frontmatter), `templates.lisp`, `feeds.lisp`, `build.lisp` |
| `site/gates/` | content gates, run by `bin/site check` |
| `site/posts/` | 239 Markdown sources, 177 published |
| `site/assets/` | stylesheet, vendored HTMX, committed diagram SVGs, redirect table |
| `docs/` | the published tree: pages, fragments, redirect stubs, feeds, `llms.txt`, `build.json` |

The generator depends on `uiop` alone. `cl-ppcre` and `yason` are replaced by
`site/src/matcher.lisp` and `site/src/json.lisp`, so a checkout builds with
SBCL and ASDF and nothing else. Diagrams are pre-rendered SVG committed under
`site/assets/diagrams/`; `bin/site render-diagrams` refreshes them offline
with node, and is the only command that needs it.

`docs/` is committed: GitHub Pages publishes the branch, so the tree is the
deploy record and `docs/build.json` names the commit that produced it.
