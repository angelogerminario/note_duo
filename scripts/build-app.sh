#!/bin/zsh
# Build the app. Usage: scripts/build-app.sh [sim|device|mac|android|linux|windows]   (default: sim)
# MODE=debug|profile|release overrides the default: sim → debug (the only mode the simulator
# runs), device → release (iOS won't launch a debug Flutter build without a debugger attached),
# mac → debug, android → release (an arm64 APK, every phone of the last years:
# app/build/app/outputs/flutter-apk/), linux and windows → release, each on a machine of its own
# (Flutter doesn't build one system's app on another; `bash scripts/build-app.sh …` where there is
# no zsh, on Windows in Git Bash): a folder that runs where it is put, app/build/linux/<arch>/release/bundle and
# app/build/windows/<arch>/runner/Release. TIME_SENSITIVE=1: lib.sh. Build number = UTC compile time (lib.sh), shown on screen as BUILD_STAMP.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
check_flutter
cd "$APP"
# Which build is in app/build/<system>, for the script that packs it: lib.sh's STAMP is new each time.
note_built() { printf 'VERSION=%s\nSTAMP=%s\n' "$VERSION" "$STAMP" > "build/$1/built"; }
case "${1:-sim}" in
  sim)    flutter build ios --simulator --"${MODE:-debug}" "${BUILD_FLAGS[@]}" ;;
  device) flutter build ios --"${MODE:-release}" "${BUILD_FLAGS[@]}" ;;
  mac)    flutter build macos --"${MODE:-debug}" "${BUILD_FLAGS[@]}" ;;
  android)
    # Android's version code is an int: minutes since 1970 (the stamp is too long for it).
    flutter build apk --"${MODE:-release}" --target-platform android-arm64 "${BUILD_FLAGS[@]}" \
      --build-number "$(( $(date -u +%s) / 60 ))" ;;
  linux)
    flutter build linux --"${MODE:-release}" "${BUILD_FLAGS[@]}"
    note_built linux ;;
  windows)
    # Windows' version is four numbers of 16 bits: the build is the days since 1970 (the stamp is
    # too long for it).
    flutter build windows --"${MODE:-release}" "${BUILD_FLAGS[@]}" \
      --build-number "$(( $(date -u +%s) / 86400 ))"
    note_built windows ;;
  *)      echo "usage: $0 [sim|device|mac|android|linux|windows]" >&2; exit 2 ;;
esac
