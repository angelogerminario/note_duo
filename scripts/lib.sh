# Sourced by the other scripts: paths, device ids, the pinned Flutter version, the build stamp.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# APP_DIR=<folder> builds/runs another Flutter project instead of the app.
APP="$ROOT/${APP_DIR:-app}"
# A value from the environment, or its line NAME=… in scripts/local.env, which git ignores.
local_env() {
  printenv "$1" && return
  [[ ! -f "$ROOT/scripts/local.env" ]] || sed -n "s/^$1=//p" "$ROOT/scripts/local.env" | tr -d "\"'" | tail -1
}
# The iPhone to install on (`xcrun devicectl list devices` shows the ids).
DEVICE_ID="$(local_env DEVICE_ID)"
# The simulator for the integration tests (`xcrun simctl list devices` shows the ids).
SIM_ID="$(local_env SIM_ID)"
# Build number = UTC compile time, yyyyMMddHHmm: always increasing, as App Store Connect requires.
NOW="$(date -u +%s)"
# The Mac's date, then Linux' and Git Bash's.
STAMP="$(date -u -r "$NOW" +%Y%m%d%H%M 2>/dev/null || date -u -d "@$NOW" +%Y%m%d%H%M)"
# The version name (pubspec's `version:` before the +), shown in Settings › About.
VERSION="$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' "$APP/pubspec.yaml")"
# The iOS app's name in Files (On My iPhone › <name>), from its Info.plist.
IOS_APP_NAME="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$APP/ios/Runner/Info.plist" 2>/dev/null || true)"
BUILD_FLAGS=(--build-number "$STAMP" --dart-define=BUILD_STAMP="$STAMP" --dart-define=APP_VERSION="$VERSION"
  --dart-define=IOS_APP_NAME="${IOS_APP_NAME:-Note Duo}")

# TIME_SENSITIVE=1: the iOS app with Runner.entitlements, so urgent notifications get through a
# Focus. Xcode needs an Apple account signed in (Settings › Accounts): it adds the capability to the
# app's id. Without one the build fails, so it is off by default (internal 1296).
[[ -z "${TIME_SENSITIVE:-}" ]] || export FLUTTER_XCODE_RUNNER_ENTITLEMENTS=Runner/Runner.entitlements

# Fails unless the installed Flutter is the one pinned in .flutter-version.
check_flutter() {
  local want have
  want="$(<"$ROOT/.flutter-version")"
  have="$(flutter --version --machine 2>/dev/null | sed -n 's/.*"frameworkVersion": *"\([^"]*\)".*/\1/p')"
  if [[ "$have" != "$want" ]]; then
    echo "Flutter ${have:-?} is installed but .flutter-version pins $want." >&2
    echo "Switch Flutter, or bump .flutter-version on purpose and rerun test-core.sh + test-ui.sh." >&2
    exit 1
  fi
}
