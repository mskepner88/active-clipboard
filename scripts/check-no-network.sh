#!/usr/bin/env bash
# Fails if first-party code depends on an HTTP client or a telemetry SDK.
# Cargo.lock is ignored: Tauri links local IPC crates that are not our network client.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
if rg -n \
  --glob '!**/Cargo.lock' \
  --glob '!**/package-lock.json' \
  --glob '!**/target/**' \
  --glob '!**/node_modules/**' \
  --glob '!**/gen/**' \
  'reqwest|ureq|isahc|attohttpc|hyper::Client|posthog|sentry::' \
  "$root/cross-platform" "$root/Sources"
then
  echo "First-party code references a network client or telemetry SDK."
  exit 1
fi
echo "No network client in first-party code."
