# Markdown Maker

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111111)](https://www.apple.com/macos/)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-native-F05138)](https://developer.apple.com/xcode/swiftui/)
[![CI](https://github.com/th3quietloop/MarkdownMaker/actions/workflows/ci.yml/badge.svg)](https://github.com/th3quietloop/MarkdownMaker/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-2ea44f)](LICENSE)

Markdown Maker is a free, open-source macOS utility that turns pasted text, individual files, and whole folders into clean Markdown. It runs locally, needs no account, and makes no network requests.

![Markdown Maker converts HTML into readable Markdown in one native macOS window.](docs/images/quick-paste.png)

## Download

[**Download Markdown Maker for macOS**](https://github.com/th3quietloop/MarkdownMaker/releases/latest/download/Markdown-Maker-macOS.zip)

Requires macOS 14 or later. Unzip the download, drag `MarkdownMaker.app` into Applications, and open it. The app is signed with Developer ID and notarized by Apple.

## Why it exists

Copying rich text into a chatbot and asking it to "convert this to Markdown" should not be a workflow. Markdown Maker keeps that small task on the Mac where the source already lives.

## What it does

- **Quick Paste:** Paste rich text, HTML, RTF, Markdown, or plain text and see the result immediately.
- **Convert a File:** Drop one file, preview the output, then save it as `.md`.
- **Bulk Convert:** Drop many files, folders, or ZIP archives and export separate files or one combined document.
- **Useful controls:** Preserve image references, add YAML frontmatter, auto-copy results, retry failures, and reveal output in Finder.
- **Native macOS experience:** Use the menu bar popover for quick work or open the full window for larger jobs.

## Supported inputs

| Input | Conversion path |
| --- | --- |
| `.html` `.htm` `.xhtml` | Local HTML-to-Markdown conversion |
| `.pdf` | PDFKit text extraction with paragraph cleanup |
| `.rtf` `.rtfd` | Attributed text converted to Markdown |
| `.doc` `.docx` `.odt` | macOS `textutil`, then local HTML conversion |
| `.txt` `.md` `.markdown` | Text pass-through |
| `.json` `.yaml` `.yml` `.xml` `.csv` `.tsv` | Fenced code block with a language tag |

Image-only and scanned PDFs need OCR before Markdown Maker can extract their text.

## Privacy

Markdown Maker has no analytics, accounts, ads, or networking code. Document contents stay on the device. The app stores preferences and recent source/output file paths in macOS `UserDefaults`; Recents can be cleared inside the app. See [PRIVACY.md](PRIVACY.md) for the full data-handling note.

## Build from source

Requirements:

- macOS 14 or later
- Xcode 15 or later

```bash
git clone https://github.com/th3quietloop/MarkdownMaker.git
cd MarkdownMaker
open MarkdownMaker.xcodeproj
```

Press `Cmd+R` in Xcode, or build from the command line:

```bash
xcodebuild \
  -project MarkdownMaker.xcodeproj \
  -scheme MarkdownMaker \
  -configuration Release \
  -destination 'platform=macOS' \
  build
```

The downloadable release is signed and notarized. Source builds remain ad-hoc signed so contributors can build locally without the maintainer's release certificate.

## Test

```bash
xcodebuild \
  -project MarkdownMaker.xcodeproj \
  -scheme MarkdownMaker \
  -destination 'platform=macOS' \
  test
```

## Project map

```text
MarkdownMaker/
|-- MarkdownMakerApp.swift
|-- ConversionStore.swift
|-- ConversionEngine.swift
|-- FormatDetector.swift
|-- HTMLToMarkdown.swift
|-- PDFExtractor.swift
|-- RTFConverter.swift
|-- AttributedStringToMarkdown.swift
|-- TextUtilService.swift
|-- MainWindowView.swift
|-- MenuBarPopoverView.swift
|-- QuickPasteView.swift
|-- FileConvertView.swift
|-- BulkExportView.swift
`-- Assets.xcassets/
```

There are no third-party runtime dependencies.

## Contributing

Bug reports and focused pull requests are welcome. Please use synthetic sample documents rather than uploading private files. Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.

## Releases and updates

Versioned releases use GitHub tags and GitHub Releases. The signing, notarization, and future update path is documented in [docs/DISTRIBUTION.md](docs/DISTRIBUTION.md).

## License

Markdown Maker is available under the [MIT License](LICENSE).
