#!/usr/bin/env bash
# Makes a copy of a built Windows or Linux app one that updates itself: adds the program that puts a new
# version in its place, and data/package.json, the version and the files it has. The last step before
# packing: a file added later would be somebody's own, and the app would leave the folder alone.
# Usage: scripts/finish-bundle.sh <folder> <windows|linux>-<x64|arm64> [--packaged]
#   --packaged: for a .deb: the folder is the system's, and new versions go into the user's own.
# VERSION and STAMP: the build's, which build-app.sh leaves in app/build/<system>/built.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
folder="$(cd "$1" && pwd)" target="$2" packaged="${3:-}"
exe=""
if [[ "$target" == windows-* ]]; then
  exe=.exe
  folder="$(cygpath -m "$folder" 2>/dev/null || echo "$folder")"  # Dart takes C:/, not Git Bash's /c/
fi
cd "$root/packages/self_update"
# An empty folder would be somebody's own to the app.
find "$folder" -mindepth 1 -type d -empty -delete
dart compile exe bin/note_duo_update.dart -o "$folder/note_duo_update$exe"
dart run tool/release.dart mark "$folder" "$VERSION" "$STAMP" "$target" ${packaged:+"$packaged"}
