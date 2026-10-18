#!/usr/bin/env bash
# Build a menu-bar .app bundle. Run this on macOS 14 or later.
set -euo pipefail

cd "$(dirname "$0")/.."

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "scripts/build-app.sh must run on macOS. On Linux, run: swift test" >&2
  exit 1
fi

swift build -c release --product ActiveClipboard
BIN_DIR="$(swift build -c release --show-bin-path)"
APP="dist/ActiveClipboard.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN_DIR/ActiveClipboard" "$APP/Contents/MacOS/ActiveClipboard"
cp AppBundle/Info.plist "$APP/Contents/Info.plist"
chmod +x "$APP/Contents/MacOS/ActiveClipboard"

# Optional. The release workflow sets this from the git tag (a leading "v" is stripped).
VERSION="${ACTIVE_CLIPBOARD_VERSION:-}"
VERSION="${VERSION#v}"
if [[ -n "$VERSION" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $VERSION" "$APP/Contents/Info.plist"
  echo "Stamped version $VERSION"
fi

echo "Built $APP"
echo "Grant Accessibility in System Settings if you want automatic paste-back."
