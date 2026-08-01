# Security Policy

## Supported version

Security fixes target the latest tagged release and the `main` branch.

## Report privately

Please do not open a public issue for a vulnerability or attach a document that contains personal data.

Use GitHub private vulnerability reporting:

https://github.com/th3quietloop/MarkdownMaker/security/advisories/new

Include the affected version, macOS version, reproduction steps, and the impact. A synthetic sample file is helpful when the issue depends on a document format.

## Scope

The highest-priority reports are issues that could:

- Read or overwrite files outside locations selected by the user
- Execute content embedded in an input document
- Expose document contents or local file paths
- Bypass macOS signing or sandbox expectations in a distributed build
