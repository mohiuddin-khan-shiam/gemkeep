# Changelog

All notable changes to `gemkeep` are documented in this file. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [Semantic Versioning](https://semver.org/).

## [0.1.0] - 2026-12-27

### Added
- Zero-runtime-dependency `LockfileParser` supporting `GEM`, `GIT`, `PATH`, `PLATFORMS`, `DEPENDENCIES`, `RUBY VERSION`, and `BUNDLED WITH` sections.
- Static `GemfileParser` for `Gemfile` and `.gemspec` files (no `eval`).
- `Auditor` checking license allow/deny lists, bare/loose constraints, unpinned git/path sources, duplicate declarations, lockfile drift, and Ruby-version compatibility hints.
- `Reporter` supporting `terminal`, `json`, `markdown`, and `spdx` (SPDX 2.3-lite SBOM) formats.
- `CLI` with `audit`, `init-policy`, `version`, and `help` commands plus explicit exit codes.
- Minitest suite, sample fixtures, and GitHub Actions CI/maintenance workflows.

### Notes
- Local test and RuboCop execution pending CI (`NOT EXECUTED LOCALLY (Ruby SDK unavailable — CI-pending)`).
