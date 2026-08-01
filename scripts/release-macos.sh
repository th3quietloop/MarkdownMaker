#!/bin/bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="$ROOT_DIR/MarkdownMaker.xcodeproj"
SCHEME="MarkdownMaker"

usage() {
  cat <<'EOF'
Build, notarize, validate, and package Markdown Maker.

Usage:
  ./scripts/release-macos.sh [output-directory]

Environment overrides:
  DEVELOPER_ID_IDENTITY  Full Developer ID Application identity
  DEVELOPMENT_TEAM       Apple Developer team identifier
EOF
}

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  usage
  exit 0
fi

command -v xcodebuild >/dev/null || { echo "Xcode command line tools are required." >&2; exit 1; }
command -v security >/dev/null || { echo "The macOS security tool is required." >&2; exit 1; }

BUILD_SETTINGS="$(
  xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration Release -showBuildSettings 2>/dev/null
)"
VERSION="$(printf '%s\n' "$BUILD_SETTINGS" | awk -F ' = ' '/ MARKETING_VERSION = / { print $2; exit }')"
BUILD_NUMBER="$(printf '%s\n' "$BUILD_SETTINGS" | awk -F ' = ' '/ CURRENT_PROJECT_VERSION = / { print $2; exit }')"

if [[ -z "$VERSION" || -z "$BUILD_NUMBER" ]]; then
  echo "Could not read the release version and build number from the Xcode project." >&2
  exit 1
fi

OUTPUT_DIR="${1:-$ROOT_DIR/dist/v$VERSION}"
ARCHIVE_PATH="$OUTPUT_DIR/MarkdownMaker.xcarchive"
EXPORT_PATH="$OUTPUT_DIR/notarized"
OPTIONS_PATH="$OUTPUT_DIR/NotarizeOptions.plist"
ZIP_PATH="$OUTPUT_DIR/Markdown-Maker-macOS.zip"
CHECKSUM_PATH="$ZIP_PATH.sha256"

verify_bundle_metadata() {
  local app_path="$1"
  local label="$2"
  local actual_version
  local actual_build

  actual_version="$(plutil -extract CFBundleShortVersionString raw "$app_path/Contents/Info.plist")"
  actual_build="$(plutil -extract CFBundleVersion raw "$app_path/Contents/Info.plist")"

  if [[ "$actual_version" != "$VERSION" || "$actual_build" != "$BUILD_NUMBER" ]]; then
    echo "$label has version $actual_version build $actual_build; expected $VERSION build $BUILD_NUMBER." >&2
    exit 1
  fi
}

verify_source_version_labels() {
  local matches

  matches="$(
    find "$ROOT_DIR/MarkdownMaker" -type f -name '*.swift' \
      -exec grep -EnH 'Version[[:space:]]+[0-9]+\.[0-9]+\.[0-9]+' {} + || true
  )"

  if [[ -n "$matches" ]]; then
    echo "Hard-coded app version label found in Swift source:" >&2
    printf '%s\n' "$matches" >&2
    echo "Read the visible version from the app bundle instead." >&2
    exit 1
  fi
}

verify_source_version_labels

if [[ -e "$OUTPUT_DIR" ]]; then
  echo "Output already exists: $OUTPUT_DIR" >&2
  echo "Choose a new output directory or remove the old release artifacts after reviewing them." >&2
  exit 1
fi

IDENTITIES="$(
  security find-identity -p codesigning -v 2>/dev/null |
    sed -n 's/.*"\(Developer ID Application:[^"]*\)"/\1/p'
)"

if [[ -n "${DEVELOPER_ID_IDENTITY:-}" ]]; then
  SIGNING_IDENTITY="$DEVELOPER_ID_IDENTITY"
else
  IDENTITY_COUNT="$(printf '%s\n' "$IDENTITIES" | sed '/^$/d' | wc -l | tr -d ' ')"
  if [[ "$IDENTITY_COUNT" -eq 0 ]]; then
    echo "No Developer ID Application identity was found in the keychain." >&2
    exit 1
  fi
  if [[ "$IDENTITY_COUNT" -gt 1 ]]; then
    echo "Multiple Developer ID identities were found. Set DEVELOPER_ID_IDENTITY explicitly." >&2
    exit 1
  fi
  SIGNING_IDENTITY="$IDENTITIES"
fi

TEAM_ID="${DEVELOPMENT_TEAM:-$(printf '%s' "$SIGNING_IDENTITY" | sed -n 's/.*(\([A-Z0-9]\{10\}\))$/\1/p')}"
if [[ -z "$TEAM_ID" ]]; then
  echo "Could not determine the Apple Developer team. Set DEVELOPMENT_TEAM explicitly." >&2
  exit 1
fi

mkdir -p "$OUTPUT_DIR"
plutil -create xml1 "$OPTIONS_PATH"
plutil -insert method -string developer-id "$OPTIONS_PATH"
plutil -insert destination -string upload "$OPTIONS_PATH"
plutil -insert signingStyle -string manual "$OPTIONS_PATH"
plutil -insert signingCertificate -string "Developer ID Application" "$OPTIONS_PATH"

echo "Running tests..."
xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -destination 'platform=macOS' \
  test

echo "Creating signed archive..."
xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$ARCHIVE_PATH" \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="$SIGNING_IDENTITY" \
  OTHER_CODE_SIGN_FLAGS='--timestamp' \
  archive

verify_bundle_metadata \
  "$ARCHIVE_PATH/Products/Applications/MarkdownMaker.app" \
  "Archived app"

echo "Uploading to Apple for notarization..."
xcodebuild \
  -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportOptionsPlist "$OPTIONS_PATH" \
  -allowProvisioningUpdates

echo "Waiting for Apple to finish notarization..."
for ATTEMPT in $(seq 1 60); do
  if xcodebuild \
    -exportNotarizedApp \
    -archivePath "$ARCHIVE_PATH" \
    -exportPath "$EXPORT_PATH"; then
    break
  fi

  if [[ "$ATTEMPT" -eq 60 ]]; then
    echo "Notarization did not finish within 20 minutes." >&2
    exit 1
  fi

  sleep 20
done

APP_PATH="$EXPORT_PATH/MarkdownMaker.app"

echo "Validating the notarized app..."
verify_bundle_metadata "$APP_PATH" "Notarized app"
xcrun stapler validate "$APP_PATH"
codesign --verify --deep --strict --verbose=2 "$APP_PATH"
spctl --assess --type execute --verbose=4 "$APP_PATH"

echo "Creating the public download..."
ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$ZIP_PATH"
CHECKSUM="$(shasum -a 256 "$ZIP_PATH" | awk '{ print $1 }')"
printf '%s  %s\n' "$CHECKSUM" "$(basename "$ZIP_PATH")" > "$CHECKSUM_PATH"

echo
echo "Release artifacts are ready:"
echo "  $ZIP_PATH"
echo "  $CHECKSUM_PATH"
