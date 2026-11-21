# Changelog

All notable changes to this project are documented here. The project follows
[Semantic Versioning](https://semver.org/spec/v2.0.0.html) and uses the
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) format.

## [2.1.0] - 2026-11-21

### Added

- Six IAM/PAM analyzers: identity lifecycle, federation assurance, privacy-credential
  proofs, secret and lease hygiene, mesh ACL boundaries, and JIT PAM sessions.
- A shared fail-closed evidence layer with deterministic risk, action, and reason
  output.
- Cross-row collision and concurrent-grant checks.
- Representative CSV fixtures and native tests for every new analyzer.
- A documented sovereignty invariant and reference capability mapping.

### Changed

- Expanded the CLI, README, CI matrix, and ASDF system from six to twelve tools.
- Raised the system version to 2.1.0.

### Verified

- 70 tests and 282 assertions pass under SBCL.

## [2.0.0] - 2026-11-21

### Changed

- Ported all six security automation assistants to Common Lisp for SBCL.
- Replaced the previous runtime and external test framework with SBCL, ASDF,
  UIOP, and the included native test runner.
- Preserved the input contracts, deterministic behavior, sample data, and
  CSV/EDN output formats.
- Updated the repository description, topics, and source-language metadata to
  identify the current Common Lisp/SBCL implementation.

### Added

- A unified command-line interface through `run.lisp`.
- Standalone native executable builds through `build.lisp`.
- ASDF library and test-system integration.
- CI checks for all six commands, native builds, CSV round trips, and language
  metadata.

### Verified

- The native test suite contains 50 tests and 198 assertions with no failures.
- The standalone executable and all sample-data workflows pass in CI.

## [0.1.0] - 2026-08-29

### Added

- Initial public release of the six security automation assistants. The tagged
  archive preserves the original implementation for reproducibility.

[2.1.0]: https://github.com/nurazhardotcom/security-tools/compare/v2.0.0...v2.1.0
[2.0.0]: https://github.com/nurazhardotcom/security-tools/compare/v0.1.0...v2.0.0
[0.1.0]: https://github.com/nurazhardotcom/security-tools/releases/tag/v0.1.0
