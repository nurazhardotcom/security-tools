# security-tools

Six deterministic security automation assistants, implemented entirely in
Common Lisp and built for SBCL. The system has no third-party library
dependencies: ASDF and UIOP come with SBCL.

Release notes and migration history are recorded in [CHANGELOG.md](CHANGELOG.md).

## Requirements

- [SBCL](https://www.sbcl.org/) with ASDF 3 and UIOP
- A UTF-8 locale is recommended for data containing non-ASCII text

No Quicklisp setup or separate package installation is needed.

## Quickstart

Run from the repository root. During development, `run.lisp` loads the ASDF
system and invokes the CLI:

```sh
sbcl --script run.lisp help
sbcl --script run.lisp prioritize data/vulns.csv
sbcl --script run.lisp triage data/findings.csv
sbcl --script run.lisp classify data/requests.csv
sbcl --script run.lisp tickets data/policies.csv
sbcl --script run.lisp match data/roles.csv data/jobs.csv
sbcl --script run.lisp summarize data/access_reviews.csv
```

The first five commands write CSV to standard output. Supply the optional
output path to write a file instead. `summarize` writes a deterministic EDN
report to standard output; its optional path receives a CSV containing
duplicate, orphaned, unused, and usage-unknown access rows.

```sh
sbcl --script run.lisp prioritize data/vulns.csv prioritized.csv
sbcl --script run.lisp match data/roles.csv data/jobs.csv matched.csv
sbcl --script run.lisp summarize data/access_reviews.csv flags.csv
```

Fields containing commas, double quotes, or newlines are quoted according to
RFC 4180. CRLF input, escaped quotes, embedded newlines, blank lines, and the
original tools' lenient parsing behavior are supported.

## Tools and data contracts

| Command | Input columns | Behavior and appended/output columns |
| --- | --- | --- |
| `prioritize` | `cve`, `cvss`, `severity`, `exploit_poc`, `asset_criticality`, `exposure` | Weighted 0–10 scoring and descending sort; appends `score`, `priority`, `due_in_days`, `rationale`. |
| `triage` | `finding_id`, `title`, `severity`, `cvss`, `asset_criticality`, `status`, `age_days` | Applies the ordered finding rule table; appends `action`, `priority`, `due_hours`, `reason`. |
| `classify` | `request_id`, `requester`, `role`, `privilege`, `justification`, `duration_days`, `emergency`, `approver` | Applies duration, justification, and keyword rules; appends `decision`, `risk_level`, `reason`. |
| `tickets` | `policy_id`, `title`, `control`, `description`, `owner`, `risk_level`, `source` | Adds ticket identifiers, a multiline description with acceptance criteria, priority, due days, and assignee while preserving policy fields. |
| `match` | Roles: `role_id`, `role_title`, `keywords`; jobs: `user`, `title`, `dept` | Deterministic role-title token overlap; appends `best_role`, `score`, `confidence`, `matched_keywords`, `alternatives`. |
| `summarize` | `user`, `system`, `permission`, `owner`, `last_used_days`, `status` | Reports counts, grants by system/owner, duplicates, unowned access, access unused for more than 90 days, and unknown usage. |

Numeric fields accept finite decimal strings; blank or invalid values follow each
tool's documented missing-value rules. The sample CSV files under `data/`
demonstrate these contracts and are used by the tests. Column order is stable. Equal vulnerability scores retain input
order; equal role scores are ordered by `role_id`.

## Standalone executable

Build a self-contained SBCL executable, then put `bin` on `PATH` or invoke it
directly:

```sh
sbcl --noinform --non-interactive --load build.lisp
bin/security-tools help
bin/security-tools prioritize data/vulns.csv
```

The saved executable starts without ASDF or a source checkout. Build output
under `bin/` is not committed. Re-run the build after modifying source files.
Invalid commands, missing arguments, and file errors return a nonzero exit
status; `help`, `--help`, and `-h` print usage.

## Tests and CI

The native Common Lisp tests use a small included test runner, not an external
test framework:

```sh
sbcl --script test/run-tests.lisp
```

A successful run exits with status 0. Any failed assertion, uncaught error,
or wrong output exits nonzero. Unit tests cover every tool, sample-data
expectations, numerical boundaries, deterministic ordering, CSV quoting, and
EDN serialization. CI also builds the executable and checks all six
commands using the sample CSV files.

## ASDF and library usage

From the repository root:

```sh
sbcl --noinform --non-interactive \
  --eval '(require :asdf)' \
  --eval '(asdf:load-asd (merge-pathnames "security-tools.asd" (uiop:getcwd)))' \
  --eval '(asdf:load-system "security-tools")' \
  --eval '(asdf:test-system "security-tools")'
```

Another ASDF project can declare `:depends-on ("security-tools")` when the
checkout is in ASDF's source registry. `security.core` handles CSV and ordered
rows; tool transformation functions live in `security.prioritizer`,
`security.summarizer`, `security.triage`, `security.classifier`,
`security.tickets`, and `security.matcher`. Use `security.core:read-csv-file`
to read input, `security.core:row-get` to inspect a row, and
`security.core:maps->csv` to serialize results.

As a minimal example, load the system in the SBCL REPL and evaluate:

```lisp
(let ((findings (security.core:read-csv-file "data/vulns.csv")))
  (security.prioritizer:prioritize findings))
```

## Layout and design

```text
src/
  packages.lisp       Package boundaries
  core.lisp           Ordered rows, CSV, numeric and string helpers
  prioritizer.lisp    Weighted vulnerability prioritization
  summarizer.lisp     Access rollups and deterministic EDN output
  triage.lisp         Ordered finding triage rules
  classifier.lisp     Privileged-access classification rules
  tickets.lisp        Policy ticket templates
  matcher.lisp        Role matching with ranked alternatives
  cli.lisp            I/O and argument handling
test/                 Native test framework and behavior tests
data/                 Sample CSV inputs
run.lisp              Development CLI entry point
build.lisp            Standalone executable builder
security-tools.asd    Main and test ASDF systems
```

Transformation functions are side-effect free. File I/O is separate, CLI
usage is handled in one place, rows preserve insertion order, and every
report has stable key ordering. Fixes for tied rounding and exact CSV
end-of-input behavior are covered by tests rather than left to implementation
defaults.
