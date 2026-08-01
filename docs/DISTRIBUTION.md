# Distribution and Updates

Markdown Maker ships as a free, open-source project with both source archives and a signed, notarized macOS app. GitHub Releases is the download and update channel.

## Release channels

### Source release

1. Update `MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`, and `CHANGELOG.md`.
2. Run tests, a Release build, and Xcode Analyze.
3. Commit the release changes.
4. Tag the commit with a version such as `v0.1.1`.
5. Push the tag and create a GitHub Release.

GitHub automatically provides `.zip` and `.tar.gz` source downloads for each release.

### Signed binary release

A drag-to-Applications download is signed with a **Developer ID Application** certificate, uses the hardened runtime, is notarized by Apple, and includes a stapled notarization ticket. An Apple Development certificate is not a substitute for Developer ID distribution.

The release artifact should be a universal app containing both Apple silicon and Intel slices, which the current Release configuration already builds.

## Automated binary release

The release script keeps personal signing details out of source control. It discovers the installed Developer ID identity when it runs, extracts the team identifier locally, archives the universal app, uploads it to Apple, waits for notarization, exports the stapled app, validates it with Gatekeeper, and creates a ZIP plus SHA-256 checksum.

Before running it:

1. Bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in Xcode.
2. Update `CHANGELOG.md`.
3. Confirm Xcode is signed into the paid Apple Developer account.
4. Confirm a valid Developer ID Application certificate is installed.

Then run:

```bash
./scripts/release-macos.sh
```

Artifacts are written to `dist/v<version>/`. The script refuses to overwrite an existing version folder.

To publish a new GitHub release:

```bash
gh release create "v<version>" \
  "dist/v<version>/Markdown-Maker-macOS.zip" \
  "dist/v<version>/Markdown-Maker-macOS.zip.sha256" \
  --title "Markdown Maker <version>" \
  --notes-file release-notes.md
```

The stable download URL used by the README and portfolio is:

```text
https://github.com/th3quietloop/MarkdownMaker/releases/latest/download/Markdown-Maker-macOS.zip
```

## Manual binary release checklist

1. Install a valid Developer ID Application certificate in the release keychain.
2. Set a production bundle identifier and signing team in a release-only Xcode configuration.
3. Archive the app in Release mode.
4. Export with Developer ID signing and the hardened runtime enabled.
5. Verify the signature and entitlements.
6. Submit the archive to Apple through Xcode or submit a signed ZIP with `notarytool`.
7. Export the accepted app and validate its stapled ticket.
8. Create a new ZIP from the notarized, stapled app.
9. Verify the packaged app with Gatekeeper on a second Mac or clean macOS user account.
10. Publish the ZIP and its SHA-256 checksum on the matching GitHub Release.

Useful validation commands:

```bash
codesign --verify --deep --strict --verbose=2 MarkdownMaker.app
codesign -dvvv --entitlements - MarkdownMaker.app
spctl --assess --type execute --verbose=4 MarkdownMaker.app
```

If using `notarytool`, package and notarize after the app is correctly signed:

```bash
ditto -c -k --keepParent MarkdownMaker.app MarkdownMaker.zip
xcrun notarytool submit MarkdownMaker.zip \
  --keychain-profile "MARKDOWN_MAKER_NOTARY" \
  --wait
xcrun stapler staple MarkdownMaker.app
ditto -c -k --sequesterRsrc --keepParent \
  MarkdownMaker.app Markdown-Maker-macOS.zip
```

Never commit certificates, private keys, Apple team identifiers, App Store Connect keys, notary credentials, or keychain exports.

## Update strategy

### Recommended for the first releases

Use GitHub Releases and a visible version number in Settings. Add a small "Check for Updates" command that opens the repository's Releases page. This has almost no maintenance burden and keeps update installation explicit.

### Recommended after releases become frequent

Add Sparkle 2 for signed in-app updates when all of these are true:

- Notarized binaries are published consistently.
- Release signing is automated and repeatable.
- An appcast can be hosted reliably.
- Update signing keys have a secure backup and rotation plan.

Do not add an update framework before the signed binary pipeline works end to end. An updater cannot repair an untrusted or unnotarized initial install.

## Versioning

- `MARKETING_VERSION` is the user-facing version, such as `0.2.0`.
- `CURRENT_PROJECT_VERSION` is an integer build number and must increase for every binary release.
- Git tags use the user-facing version with a `v` prefix, such as `v0.2.0`.
- Release notes should describe user-visible changes, privacy changes, and known limitations.
