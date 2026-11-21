# Changelog

All notable changes to this project are documented here. The project follows
[Semantic Versioning](https://semver.org/spec/v2.0.0.html) and uses the
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) format.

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

[2.0.0]: https://github.com/nurazhardotcom/security-tools/compare/v0.1.0...v2.0.0
[0.1.0]: https://github.com/nurazhardotcom/security-tools/releases/tag/v0.1.0
