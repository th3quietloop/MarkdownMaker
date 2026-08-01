# Contributing

Thanks for helping improve Markdown Maker.

## Before opening an issue

- Search existing issues first.
- Include the macOS version, app version, input format, and expected result.
- Use a small synthetic sample that reproduces the problem.
- Do not upload private, confidential, or employer-owned documents.

## Local setup

1. Fork and clone the repository.
2. Open `MarkdownMaker.xcodeproj` in Xcode 15 or later.
3. Build the `MarkdownMaker` scheme on macOS 14 or later.
4. Run the tests before submitting a change.

```bash
xcodebuild \
  -project MarkdownMaker.xcodeproj \
  -scheme MarkdownMaker \
  -destination 'platform=macOS' \
  test
```

## Pull requests

- Keep each pull request focused on one problem.
- Explain the user-facing reason for the change.
- Add or update tests when conversion behavior changes.
- Preserve local-only processing unless a proposal has been discussed first.
- Do not add analytics, telemetry, or a network dependency without explicit project discussion.
- Keep generated build output, signing files, and user-specific Xcode data out of commits.

## Conversion fixtures

Test files must be synthetic, public-domain, or authored specifically for the test suite. Remove document metadata before committing a binary fixture.
