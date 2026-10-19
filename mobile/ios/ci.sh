#!/usr/bin/env bash
# Unsigned iOS simulator build and unit tests. Run on a Mac with Xcode.
set -euo pipefail
cd "$(dirname "$0")"

python3 - << 'PY'
import pathlib
import re
root = pathlib.Path("Keyboard")
swift = "\n".join(path.read_text() for path in root.rglob("*.swift"))
plist = (root / "Info.plist").read_text()
if not re.search(r"<key>RequestsOpenAccess</key>\s*<false\s*/>", plist):
    raise SystemExit("Keyboard Info.plist must set RequestsOpenAccess to false.")
for banned in ("buymeacoffee", "ko-fi", "kofi", "URLSession", "http://", "https://", "UIApplication.shared.open"):
    if banned in swift:
        raise SystemExit(f"Keyboard source contains {banned!r}. The tip link stays in the app.")
print("Keyboard privacy check passed.")
PY

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "xcodebuild is not available. Skip the simulator build on this machine."
  exit 0
fi

DEVICE_LINE="$(xcrun simctl list devices available | grep -E 'iPhone' | head -n 1 || true)"
if [[ -z "${DEVICE_LINE}" ]]; then
  echo "No available iPhone simulator."
  exit 1
fi
NAME="$(printf '%s\n' "${DEVICE_LINE}" | sed -E 's/^[[:space:]]*([^(]+) \(.*/\1/' | sed -E 's/[[:space:]]+$//')"
echo "Using simulator: ${NAME}"

xcodebuild \
  -project ActiveClipboardSnippets.xcodeproj \
  -scheme ActiveClipboardSnippets \
  -destination "platform=iOS Simulator,name=${NAME}" \
  -sdk iphonesimulator \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGN_ENTITLEMENTS="" \
  test
