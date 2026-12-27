#!/bin/sh
# /usr/bin/note-duo, in the .deb: opens the newest Note Duo there is. The package's own is in /usr/lib, which
# only the system may change; the versions the app gets by itself go into the user's own folder
# (packages/self_update, InstalledApp.userPlace).
package=/usr/lib/note-duo
case "${XDG_DATA_HOME:-}" in
  /*) own="$XDG_DATA_HOME/note-duo-app/note-duo" ;;
  *) own="${HOME:-}/.local/share/note-duo-app/note-duo" ;;
esac
export NOTE_DUO_START="$0"

build() {
  number=$(sed -n 's/^ *"build": "\([0-9]\{12\}\)",*$/\1/p' "$1/data/package.json" 2>/dev/null)
  echo "${number:-0}"
}

# Its owner's only: root, or another user, never runs a program out of somebody's folder.
if [ -x "$own/note_duo" ] && [ -O "$own" ] && [ -O "$own/note_duo" ] &&
  [ "$(build "$own")" -gt "$(build "$package")" ]; then
  "$own/note_duo" "$@"
  code=$?
  # 127: a library it needs isn't on this system. The package's runs then, and offers the newest package.
  [ "$code" -eq 127 ] || exit "$code"
fi
exec "$package/note_duo" "$@"
