# Is the version chain coherent in both repositories? {#sdlc-coherence}

Yes, after this pass: **security-tools** now has the `v2.2.0` tag its changelog promised, and **pdpa-sg** no longer advertises `v0.5.0` while its code says `0.5.1`. Both suites are green at the counts their docs quote, and both fixes are pushed.

- `security-tools`: tag `v2.2.0` was missing; suite was 97 tests / 1020 assertions while `CHANGELOG.md` said 92 / 589.
- `pdpa-sg`: `README.md` said `v0.5.0` under a `VERSION` of `0.5.1`, and the `0.5.1` heading had no compare link.
- New guards: `changelog-links-every-version` (security-tools) and `release-version-coherent` (pdpa-sg).

@answer scope="security-tools 31f42f9 · pdpa-sg d477252 · SBCL 2.6.6 · offline"
@meta locale=en

## What disagreed before the edits {#before}

| Where | Claimed | Actual | Fix |
| --- | --- | --- | --- |
| security-tools tag | release 2.2.0 in README and CHANGELOG | no `v2.2.0` tag, local or on origin | annotated tag at the release commit, pushed |
| security-tools counts | 92 tests / 589 assertions | 97 tests / 1020 assertions | restate the measured counts |
| security-tools links | all versions linked in `CHANGELOG.md` | `[2.2.0]:` reference absent | add the v2.1.0...v2.2.0 compare link |
| pdpa-sg stamp | `pdpa-sg v0.5.0` in the README stamp | `VERSION`, ASDF and `*toolkit-version*` all 0.5.1 | restate the README stamp |
| pdpa-sg links | changelog links for every version | no `[0.5.1]:`, Unreleased based on v0.5.0 | add link, rebase Unreleased on v0.5.1 |

Three of the five were prose; two were the missing edges that prose depends on — a tag and a guard test.

## What changed, file by file {#changes}

`security-tools` commit **31f42f9**, tagged `v2.2.0`:

@facts id=st-changes
| `CHANGELOG.md` | count restated; `[2.2.0]:` link added |
| `test/coherence-test.lisp` | `changelog-links-every-version` added |

`pdpa-sg` commit **d477252**, rebased onto origin/main after an unrelated commit:

@facts id=psg-changes
| `README.md` | stamp `v0.5.0` to `v0.5.1`; suite line to 103 / 16 |
| `CHANGELOG.md` | `[0.5.1]:` link; Unreleased now v0.5.1...main |
| `lisp/test/test.lisp` | `release-version-coherent`, five checks over VERSION, ASDF, source, README, changelog |
| `AGENTS.md`, `ARCHITECTURE.md` | quoted suite line moved with the test count |

No analyzer, rule, fixture or CLI surface changed in either repo, so no registry edit was needed.

## What guards the chain now {#guards}

@workflow id=version-chain title="One version, five readers"
| version | VERSION / +version+ | backend |
| cli | banner prints it | frontend |
| tests | equality asserted | security |
| docs | README, changelog | external |
| tag | v2.2.0 / v0.5.1 | cloud |
| version > cli | read at load |
| version > tests | asserted |
| version > docs | asserted |
| docs > tag | manual, by release | emphasis |

The tests close three of the four edges in both repos. The tag edge stays manual: `actions/checkout` clones without tags, so a tag assertion in CI would fail on a healthy tree.

## Verification {#verify}

| Check | Result |
| --- | --- |
| `sbcl --script test/run-tests.lisp` (security-tools) | 98 tests, 1025 assertions, 0 failures |
| `bin/site check` (security-tools) | check passed, exit 0 |
| `sbcl --non-interactive --load lisp/test/test.lisp` (pdpa-sg) | checks=103 tests=16 failures=0 |
| `git rev-parse 'v2.2.0^{commit}'` | 31f42f9, the release commit |
| `git rev-parse 'v0.5.1^{commit}'` | 4532594, the release commit |
| `git describe --tags` in both | names the release tag, then documentation commits |
| `git status -sb` both repos | clean, tracking origin/main |

## What is still open {#open}

`pdpa-sg`'s `v0.5.1` tag points at the release commit 4532594, whose README still says `v0.5.0`. The fix landed in d477252, after the tag. Moving a published tag rewrites history for anyone who fetched it, so it was left in place; the tagged tree keeps the old stamp and `main` is coherent.

@callout level=open-question title="Move the v0.5.1 tag or cut v0.5.2?" text="Moving the tag makes `git checkout v0.5.1` produce a coherent tree at the cost of a force-push on a published ref. Cutting v0.5.2 records the doc fix honestly but bumps a version for a prose change. Both satisfy the rule; the choice belongs to the release owner."
