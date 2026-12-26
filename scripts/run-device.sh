#!/bin/zsh
# Build (release), install and launch on your iPhone (unlocked; cable or same Wi-Fi).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
"$ROOT/scripts/build-app.sh" device
# Show devicectl's verdict lines; fail if it failed.
devicectl() {
  local out
  if ! out="$(xcrun devicectl "$@" 2>&1)"; then echo "$out" >&2; return 1; fi
  echo "$out" | grep -E "App installed|Launched" || true
}
BUILT="$APP/build/ios/iphoneos/Runner.app"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$BUILT/Info.plist")"
devicectl device install app --device "$DEVICE_ID" "$BUILT"
devicectl device process launch --terminate-existing --device "$DEVICE_ID" "$BUNDLE_ID"
