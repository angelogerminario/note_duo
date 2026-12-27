#!/usr/bin/env bash
# Installs the packages made here, starts the app, asks whether it can update itself, and on Windows
# uninstalls it. For a computer that is thrown away afterwards (.github/workflows/platforms.yml): it would
# replace a Note Duo that is installed.
# Usage: CI=true scripts/check-package.sh
set -euo pipefail
source "$(dirname "$0")/lib.sh"
[[ "${CI:-}" == true ]] || { echo "Only where nobody uses Note Duo: CI=true $0" >&2; exit 2; }
fail() { echo "check-package: $*" >&2; exit 1; }
ready() { (cd "$ROOT/packages/self_update" && dart run tool/release.dart ready "$1"); }

if [[ "$(uname -s)" == Linux ]]; then
  packages=("$APP"/build/linux/packages/*.deb)
  sudo apt-get install -y "${packages[0]}"
  ready /usr/lib/note-duo
  # Still open after 20 seconds, on a screen that isn't there.
  code=0
  timeout 20 xvfb-run -a dbus-run-session -- note-duo || code=$?
  [[ $code == 124 ]] || fail "the app closed by itself ($code)"
  exit 0
fi

programs="$(cygpath "$LOCALAPPDATA")/Programs"
folder="$programs/Note Duo"
setups=("$APP"/build/windows/packages/*-setup.exe)
install() { MSYS_NO_PATHCONV=1 "${setups[0]}" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART; }
install
ready "$(cygpath -m "$folder")"
"$folder/note_duo.exe" &
sleep 20
MSYS_NO_PATHCONV=1 tasklist /FI "IMAGENAME eq note_duo.exe" | grep -q note_duo.exe || fail "the app closed by itself"
MSYS_NO_PATHCONV=1 taskkill /F /IM note_duo.exe
sleep 2
ready "$(cygpath -m "$folder")"  # nothing of its own in its folder after it ran

# Over a version with a file this one doesn't have, and with somebody's own beside it.
sed -i 's|^ "files": \[|&\n  "data/old.txt",|' "$folder/data/package.json"
echo old > "$folder/data/old.txt"
echo mine > "$folder/mine.txt"
install
[[ ! -e "$folder/data/old.txt" ]] || fail "a file of the version before is still there"
[[ -f "$folder/mine.txt" && -f "$folder/note_duo.exe" ]] || fail "the second setup lost something"

# The uninstaller works on in a copy of itself.
MSYS_NO_PATHCONV=1 "$programs/Note Duo Setup/unins000.exe" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
for _ in $(seq 60); do [[ -e "$folder/note_duo.exe" || -e "$programs/Note Duo Setup/unins000.exe" ]] || break; sleep 1; done
[[ ! -e "$folder/note_duo.exe" ]] || fail "the app is still there after uninstalling"
[[ "$(find "$folder" -type f)" == "$folder/mine.txt" ]] || fail "uninstalling left: $(find "$folder")"
echo "The setup installs, starts, replaces and uninstalls."
