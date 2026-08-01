# Privacy

Markdown Maker is a local utility. It has no accounts, analytics, advertising, telemetry, crash-reporting SDK, or networking code.

## Document contents

Pasted content and opened documents are processed on the Mac. Markdown Maker does not upload document contents or conversion results. Output is written only when the user chooses a destination.

## Data stored on the Mac

The app stores these items in macOS `UserDefaults`:

- Conversion preferences
- The selected output-folder paths
- The last open section
- Whether onboarding has been completed
- Up to 50 recent conversion records, including source/output file paths, date, mode, and file size

Recent records do not include document contents. They can be removed individually or cleared from the Recents screen.

## Temporary files

When a ZIP archive is added to Bulk Convert, its contents are extracted into a unique folder inside the macOS temporary directory. Markdown Maker removes those temporary folders when the bulk queue is cleared or the app quits.

## System tools

Word and OpenDocument files are converted with the copy of `/usr/bin/textutil` included with macOS. Files are not sent to a third-party service.

## Network access

The application target has no network dependency and does not make HTTP requests. Links in the repository documentation are separate from the installed app.

## Reporting a concern

Do not attach private documents to a public issue. Use GitHub private vulnerability reporting for security or privacy concerns: https://github.com/th3quietloop/MarkdownMaker/security/advisories/new
