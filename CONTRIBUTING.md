# Contributing to gemkeep

Thank you for your interest in contributing!

## Guidelines

1. Keep **zero runtime dependencies** — rely strictly on the Ruby standard library in `lib/`.
2. Never use `eval` to parse untrusted `Gemfile` or `.gemspec` files.
3. Add Minitest coverage under `test/` for every new parser rule, auditor check, or report format.
4. Keep RuboCop clean (`bundle exec rubocop`) with `TargetRubyVersion: 3.2`.
5. Keep pull requests focused and include clear descriptions of behavior changes.

## Local Workflow

```bash
bundle install
bundle exec rake test
bundle exec rubocop
```
