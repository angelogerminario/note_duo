#!/usr/bin/env bash
# An update tried on one Windows (Git Bash) or Linux computer: an old and a new version, signed with a key
# made for it, and a feed on this computer only.
# Usage: scripts/update-test-desktop.sh build   both, and the signed feed, into build/update-test/
#        scripts/update-test-desktop.sh serve   the feed on http://localhost:8765 (Ctrl-C stops it)
# Then start note_duo in "build/update-test/here/Note Duo": it finds the new one.
# It shares its settings with a Note Duo installed here; quit that one first.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
port=8765
out="$ROOT/build/update-test"
case "$(uname -s)-$(uname -m)" in
  Linux-x86_64) system=linux target=linux-x64 bundle=linux/x64/release/bundle ;;
  Linux-aarch64) system=linux target=linux-arm64 bundle=linux/arm64/release/bundle ;;
  MINGW*-x86_64 | MSYS*-x86_64) system=windows target=windows-x64 bundle=windows/x64/runner/Release ;;
  *) echo "On Windows (Git Bash) or Linux; the Mac has scripts/update-test.sh" >&2; exit 2 ;;
esac
tool() { (cd "$ROOT/packages/self_update" && dart run "tool/$1.dart" "${@:2}"); }
# As Dart takes it: C:/, not Git Bash's /c/.
native() { cygpath -m "$1" 2>/dev/null || echo "$1"; }

# version, build, folder
make() {
  (cd "$APP" && flutter build "$system" --release --build-name "$1" --dart-define=BUILD_STAMP="$2" \
    --dart-define=APP_VERSION="$1" --dart-define=UPDATE_KEY="$public" \
    --dart-define=UPDATE_FEED="http://localhost:$port/update-$target.json")
  mkdir -p "$3"
  cp -R "$APP/build/$bundle/." "$3/"
  VERSION="$1" STAMP="$2" bash "$ROOT/scripts/finish-bundle.sh" "$3" "$target"
}

case "${1:-}" in
  build)
    check_flutter
    [[ ! -e "$out" ]] || { echo "$out is there already: move it away first" >&2; exit 1; }
    mkdir -p "$out/feed" "$out/work"
    at="$(native "$out")"
    public="$(tool test_key make "$at/work/key")"
    make 0.0.1 202601010000 "$out/here/Note Duo"
    make 0.0.2 "$STAMP" "$out/new/Note Duo"
    (cd "$out/new" && tar -cf - "Note Duo" | gzip > ../feed/new.tar.gz)
    printf -- '- This is the new test version.\n- It came through the updater.\n' > "$out/work/notes.md"
    tool release feed "$at/feed/new.tar.gz" "$at/work/notes.md" "http://localhost:$port/new.tar.gz" "$at/work/text.json"
    tool release seal "$at/work/text.json" "$(tool test_key sign "$at/work/key" "$at/work/text.json")" "$public" \
      "$at/feed/update-$target.json"
    echo "Ready in $out" ;;
  serve) tool serve "$(native "$out/feed")" "$port" ;;
  *) echo "usage: $0 build|serve" >&2; exit 2 ;;
esac
