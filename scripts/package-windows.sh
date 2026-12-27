#!/usr/bin/env bash
# Packs the Windows app `scripts/build-app.sh windows` built, in Git Bash on Windows: a setup for one user, a
# .zip to unpack and start, and a .tar.gz of the same folder for the app's updates. Into
# app/build/windows/packages/. The setup takes Inno Setup 6.3 or newer (winget install JRSoftware.InnoSetup).
# Usage: scripts/package-windows.sh
#   SIGN="signtool sign /fd sha256 /tr … /td sha256 /sha1 …" signs the programs and the setup, for
#   whoever has a certificate; without one Windows warns before the first start.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
arch="${ARCH:-x64}" target="windows-${ARCH:-x64}"
bundle="$APP/build/windows/$arch/runner/Release"
[[ -f "$bundle/note_duo.exe" && -f "$APP/build/windows/built" ]] ||
  { echo "Nothing built: scripts/build-app.sh windows first." >&2; exit 1; }
inno="${ISCC:-$(command -v iscc || echo "/c/Program Files (x86)/Inno Setup 6/ISCC.exe")}"
[[ -f "$inno" ]] || { echo "Inno Setup is missing: winget install JRSoftware.InnoSetup" >&2; exit 1; }
source "$APP/build/windows/built"
export VERSION STAMP

out="$APP/build/windows/packages"
mkdir -p "$out"
work="$(mktemp -d "$out/work.XXXXXX")"
mkdir "$work/Note Duo"
cp -R "$bundle/." "$work/Note Duo/"
bash "$ROOT/scripts/finish-bundle.sh" "$work/Note Duo" "$target"
if [[ -n "${SIGN:-}" ]]; then
  # Its /options are no paths of Git Bash's.
  (cd "$work/Note Duo" && MSYS_NO_PATHCONV=1 $SIGN note_duo.exe note_duo_update.exe)
fi

name="note-duo_${VERSION}_$target"
(cd "$work" && tar -cf - "Note Duo" | gzip -9 > "../$name.tar.gz")
# Windows' own tar writes a .zip too; Git's doesn't.
(cd "$work" && "${SYSTEMROOT:-C:/Windows}/System32/tar.exe" -a -cf "../$name.zip" "Note Duo")
# Its /options are no paths of Git Bash's; $f is Inno's word for the file to sign.
signed=()
[[ -z "${SIGN:-}" ]] || signed=(/DSigned "/Ssign=$SIGN \$f")
MSYS_NO_PATHCONV=1 "$inno" /Q "/DVersion=$VERSION" "/DSource=$(cygpath -w "$work/Note Duo")" \
  "/DOut=$(cygpath -w "$out")" "/DName=$name-setup" ${signed[@]+"${signed[@]}"} \
  "$(cygpath -w "$APP/windows/installer/note_duo.iss")"
rm -rf "${work:?}"
echo "$out/$name-setup.exe"
echo "$out/$name.zip"
echo "$out/$name.tar.gz"
