#!/bin/sh
# Adds Note Duo to this user's app menu, from the folder it is in: run it again after moving the
# folder. `install.sh --remove` takes the entry out. The notes are never touched.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
id=com.angelogerminario.noteduo
entry="${XDG_DATA_HOME:-$HOME/.local/share}/applications/$id.desktop"
if [ "${1:-}" = --remove ]; then
  rm -f "$entry"
  echo "Removed from the app menu."
  exit 0
fi
mkdir -p "$(dirname "$entry")"
# awk, not sed: the folder's name may hold any character. In Exec, inside its quotes, \ " ` $
# take a backslash and % is doubled, then every backslash is doubled again (the desktop entry
# specification's two rules); Icon is a plain string.
BUNDLE="$here" awk '
function quoted(s,   out, i, c) {
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    if (c == "\\") out = out "\\\\\\\\"
    else if (c == "\"" || c == "`" || c == "$") out = out "\\\\" c
    else if (c == "%") out = out "%%"
    else out = out c
  }
  return out
}
function plain(s,   out, i, c) {
  for (i = 1; i <= length(s); i++) {
    c = substr(s, i, 1)
    out = out (c == "\\" ? "\\\\" : c)
  }
  return out
}
{
  value = /^Exec=/ ? quoted(ENVIRON["BUNDLE"]) : plain(ENVIRON["BUNDLE"])
  while ((i = index($0, "@BUNDLE@")) > 0) $0 = substr($0, 1, i - 1) value substr($0, i + 8)
  print
}' "$here/data/$id.desktop" > "$entry"
echo "Note Duo is in the app menu."
