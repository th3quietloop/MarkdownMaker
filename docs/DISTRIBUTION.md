# Distribution and Updates

Markdown Maker currently ships as a source-first open-source project. This document separates the work that can happen on GitHub today from the Apple trust steps needed for a one-click binary download.

## Release channels

### Source release

This channel is available now.

1. Update `MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`, and `CHANGELOG.md`.
2. Run tests, a Release build, and Xcode Analyze.
3. Commit the release changes.
4. Tag the commit with a version such as `v0.1.1`.
5. Push the tag and create a GitHub Release.

GitHub automatically provides `.zip` and `.tar.gz` source downloads for each release.

### Signed binary release

A drag-to-Applications download should be signed with a **Developer ID Application** certificate, use the hardened runtime, be notarized by Apple, and have the notarization ticket stapled to the app. An Apple Development certificate is not a substitute for Developer ID distribution.

The release artifact should be a universal app containing both Apple silicon and Intel slices, which the current Release configuration already builds.

## Binary release checklist

1. Install a valid Developer ID Application certificate in the release keychain.
2. Set a production bundle identifier and signing team in a release-only Xcode configuration.
3. Archive the app in Release mode.
4. Export with Developer ID signing and the hardened runtime enabled.
5. Verify the signature and entitlements.
6. Submit the ZIP or DMG to Apple with `notarytool`.
7. Staple the accepted ticket.
8. Verify with Gatekeeper on a second Mac or clean macOS user account.
9. Publish the artifact and its SHA-256 checksum on the matching GitHub Release.

Useful validation commands:

```bash
codesign --verify --deep --strict --verbose=2 MarkdownMaker.app
codesign -dvvv --entitlements - MarkdownMaker.app
spctl --assess --type execute --verbose=4 MarkdownMaker.app
```

Package and notarize after the app is correctly signed:

```bash
ditto -c -k --keepParent MarkdownMaker.app MarkdownMaker.zip
xcrun notarytool submit MarkdownMaker.zip \
  --keychain-profile "MARKDOWN_MAKER_NOTARY" \
  --wait
xcrun stapler staple MarkdownMaker.app
```

Never commit certificates, private keys, App Store Connect keys, notary credentials, or keychain exports.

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
