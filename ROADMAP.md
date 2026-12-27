# Roadmap

## v0.2.0
- Support reading installed gem licenses locally via `Gem::Specification` metadata when available.
- Add `SARIF 2.1.0` export format for GitHub Code Scanning integration.
- Add transitive dependency tree rendering and reverse-dependency lookup (`gemkeep why <gem>`).

## v0.3.0
- Support multi-Gemfile monorepo auditing with shared baseline policies.
- Add inline suppression comments (`# gemkeep:ignore <rule>`) with reason enforcement.
- Add CycloneDX JSON SBOM export alongside SPDX 2.3.
