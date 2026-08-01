# Changelog

All notable changes to Markdown Maker are documented here.

The project uses semantic versioning once it reaches `1.0.0`. Until then, minor versions may include small interface or conversion changes.

## 0.1.1 - 2026-07-31

### Added

- Native menu bar and full-window workflows
- Quick Paste, single-file conversion, bulk conversion, and combined output
- Local HTML, PDF, RTF, rich-text, and structured-text conversion paths
- Recent conversions, output-folder controls, progress, cancellation, and retry states
- App icon, onboarding, settings, and keyboard shortcuts
- Unit tests and GitHub Actions CI
- Public privacy, security, contribution, and distribution documentation

### Changed

- Replaced the local development bundle identifier with `app.markdownmaker.MarkdownMaker`
- Cleaned concurrency and Xcode analyzer warnings
- Added cleanup for temporary ZIP extraction folders when the app quits

### Known limitations

- Scanned PDFs need OCR before text extraction
- A notarized binary download is not available until the project has a Developer ID Application certificate
- Very large folder and ZIP discovery currently begins on the main app process and may take a moment before files appear
