#!/usr/bin/env bash
# Sign dist/ActiveClipboard.app with a Developer ID certificate, wrap it in a DMG,
# notarize that DMG with notarytool, and staple the ticket.
# Run on macOS, after scripts/build-app.sh. Secrets are read from the environment
# and are documented by name in docs/RELEASING.md.
set -euo pipefail

cd "$(dirname "$0")/.."

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "scripts/sign-release.sh must run on macOS." >&2
  exit 1
fi

APP="dist/ActiveClipboard.app"
if [[ ! -d "$APP" ]]; then
  echo "Missing $APP. Run scripts/build-app.sh first." >&2
  exit 1
fi

required=(
  DEVELOPER_ID_CERTIFICATE_P12
  DEVELOPER_ID_CERTIFICATE_PASSWORD
  NOTARYTOOL_APPLE_ID
  NOTARYTOOL_TEAM_ID
  NOTARYTOOL_APP_PASSWORD
)
for name in "${required[@]}"; do
  if [[ -z "${!name:-}" ]]; then
    echo "Missing signing secret: $name" >&2
    exit 1
  fi
done

VERSION="${ACTIVE_CLIPBOARD_VERSION:-}"
VERSION="${VERSION#v}"
if [[ -z "$VERSION" ]]; then
  VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")"
fi

WORK="${RUNNER_TEMP:-$(mktemp -d)}"
KEYCHAIN="$WORK/active-clipboard-signing.keychain-db"
KEYCHAIN_PASSWORD="$(openssl rand -base64 32)"
CERT="$WORK/developer-id.p12"
DMG="dist/ActiveClipboard-${VERSION}.dmg"

cleanup() {
  security delete-keychain "$KEYCHAIN" >/dev/null 2>&1 || true
  rm -f "$CERT"
}
trap cleanup EXIT

printf '%s' "$DEVELOPER_ID_CERTIFICATE_P12" | base64 -D > "$CERT"

security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security set-keychain-settings -lut 21600 "$KEYCHAIN"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security import "$CERT" -k "$KEYCHAIN" -P "$DEVELOPER_ID_CERTIFICATE_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >/dev/null
security list-keychains -d user -s "$KEYCHAIN" $(security list-keychains -d user | tr -d '"')

IDENTITY="$(security find-identity -v -p codesigning "$KEYCHAIN" | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -n 1)"
if [[ -z "$IDENTITY" ]]; then
  echo "The imported certificate has no Developer ID Application identity." >&2
  exit 1
fi

echo "Signing with: $IDENTITY"
codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
codesign --verify --strict --verbose=2 "$APP"

rm -f "$DMG"
hdiutil create -volname "Active Clipboard" -srcfolder "$APP" -ov -format UDZO "$DMG"

xcrun notarytool submit "$DMG" \
  --apple-id "$NOTARYTOOL_APPLE_ID" \
  --team-id "$NOTARYTOOL_TEAM_ID" \
  --password "$NOTARYTOOL_APP_PASSWORD" \
  --wait

xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"

echo "Notarized and stapled $DMG"
