# gemkeep

Zero-runtime-dependency Ruby `Gemfile`, `Gemfile.lock`, and `.gemspec` policy auditor.

`gemkeep` inspects Ruby dependency manifests statically (never calling `eval` on untrusted files) and flags:

- **License policy violations** — denied licenses, allowlist mismatches, and unknown licenses in strict mode
- **Unpinned or loose constraints** — bare `gem 'foo'`, `>= 0`, and unbounded `>= x.y` declarations
- **Mutable source risks** — `git:` / `github:` sources without immutable `ref:` or `tag:`, and local `path:` sources
- **Duplicate gem declarations** — same gem declared multiple times with line-number references
- **Lockfile drift** — gems declared in `Gemfile` that are absent from `Gemfile.lock`
- **Ruby compatibility hints** — EOL Ruby baselines (`< 3.1`), `Gemfile` vs `Gemfile.lock` minor-version mismatches, and gemspec `required_ruby_version` checks

Reports export cleanly as **terminal tables**, **JSON**, **Markdown**, and **SPDX 2.3-lite SBOM JSON**.

## Verification Status

> **Local verification:** `NOT EXECUTED LOCALLY (Ruby SDK unavailable — CI-pending)`.
> No test or RuboCop outputs have been fabricated. Automated execution is configured in [`.github/workflows/ci.yml`](.github/workflows/ci.yml) for Ruby `3.2` and `3.3`.

## Requirements

- Ruby `>= 3.2.0` (uses Ruby standard library only at runtime)
- Development/CI: `minitest`, `rake`, `rubocop`

## Quick Start

```bash
bundle install
bundle exec exe/gemkeep audit examples \
  --gemfile examples/Gemfile.sample \
  --lockfile examples/Gemfile.lock.sample \
  --policy examples/policy.json \
  --format terminal
```

### Generate Reports

```bash
# JSON report
bundle exec exe/gemkeep audit --gemfile examples/Gemfile.sample --lockfile examples/Gemfile.lock.sample --policy examples/policy.json --format json

# Markdown report
bundle exec exe/gemkeep audit --gemfile examples/Gemfile.sample --lockfile examples/Gemfile.lock.sample --policy examples/policy.json --format markdown

# SPDX 2.3-lite SBOM
bundle exec exe/gemkeep audit --gemfile examples/Gemfile.sample --lockfile examples/Gemfile.lock.sample --policy examples/policy.json --format spdx -o sbom.spdx.json

# Generate a starter policy file
bundle exec exe/gemkeep init-policy --output policy.json
```

### Exit Codes

| Code | Meaning |
| --- | --- |
| `0` | Audit passed (below `--fail-on` threshold) |
| `1` | Policy findings met or exceeded `--fail-on` threshold (`error` default, `warn`, or `none`) |
| `2` | CLI usage, missing file, or JSON parsing error |

## Running Tests & Linting

```bash
bundle exec rake test
bundle exec rubocop
```

## Architecture

- `lib/gemkeep/lockfile_parser.rb` — Parses `GEM`, `GIT`, `PATH`, `PLATFORMS`, `DEPENDENCIES`, `RUBY VERSION`, and `BUNDLED WITH` sections.
- `lib/gemkeep/gemfile_parser.rb` — Static regex/state parser for `Gemfile` and `.gemspec` (no `eval`).
- `lib/gemkeep/auditor.rb` — Evaluates license, constraint, source, duplicate, drift, and Ruby-version rules.
- `lib/gemkeep/reporter.rb` — Renders terminal, JSON, Markdown, and SPDX-lite SBOM output.
- `lib/gemkeep/cli.rb` — OptionParser-based CLI with injectable I/O streams for unit testing.

## License

MIT — Copyright (c) 2026 S. M. Mohiuddin Khan Shiam.
