# Security Policy

## Supported Versions

| Version | Supported |
| --- | --- |
| `0.1.x` | Yes |

## Reporting a Vulnerability

Please do not open public issues for security vulnerabilities (such as regex denial-of-service in parsers, path traversal when writing reports, or unexpected code execution).

Report concerns privately to the maintainer with:

- Affected file and version
- Minimal reproduction input
- Expected vs. actual behavior

`gemkeep` is designed to parse dependency files statically without invoking `eval`.
