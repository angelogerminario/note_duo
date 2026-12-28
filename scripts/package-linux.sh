#!/usr/bin/env bash
# Packs the Linux app `scripts/build-app.sh linux` built, on Debian or Ubuntu: a .deb (it brings
# what the app needs, and its place in the app menu) and a .tar.gz of the same folder for the
# other systems (its install.sh adds it to the menu), which is what the app's updates are too.
# Into app/build/linux/packages/.
# The .deb runs where the building system's libraries are, or newer ones: build it on Ubuntu 24.04.
# Usage: scripts/package-linux.sh   (MAINTAINER="Name <address>" for the .deb's)
set -euo pipefail
source "$(dirname "$0")/lib.sh"
id=com.angelogerminario.noteduo
arch="$(dpkg --print-architecture)"
case "$arch" in
  amd64) bundle="$APP/build/linux/x64/release/bundle" target=linux-x64 ;;
  arm64) bundle="$APP/build/linux/arm64/release/bundle" target=linux-arm64 ;;
  *) echo "Flutter builds no Linux app for $arch." >&2; exit 1 ;;
esac
[[ -x "$bundle/note_duo" && -f "$APP/build/linux/built" ]] ||
  { echo "Nothing built: scripts/build-app.sh linux first." >&2; exit 1; }
source "$APP/build/linux/built"
export VERSION STAMP

out="$APP/build/linux/packages"
mkdir -p "$out"
work="$(mktemp -d "$out/work.XXXXXX")"
root="$work/root" lib="$work/root/usr/lib/note-duo"
name="note-duo_${VERSION}_$arch"

mkdir -p "$lib" "$root/usr/bin" "$root/usr/share/applications" \
  "$root/usr/share/icons/hicolor/512x512/apps" "$root/DEBIAN" "$work/debian"
cp -R "$bundle/." "$lib/"
# path_provider's Android side, built here too where there is a JDK: nothing on Linux loads it, and
# it would make the package ask for Java.
rm -f "$lib/lib/libdartjni.so"

# For the other systems: the folder as built, which updates itself.
mkdir "$work/tar"
cp -R "$lib" "$work/tar/note-duo"
bash "$ROOT/scripts/finish-bundle.sh" "$work/tar/note-duo" "$target"
chmod -R u=rwX,go=rX "$work/tar/note-duo"
tar --owner=0 --group=0 -czf "$out/$name.tar.gz" -C "$work/tar" note-duo

# The .deb has its own entry in the app menu.
rm "$lib/install.sh"
sed -e 's|^Exec=.*|Exec=/usr/bin/note-duo|' -e "s|^Icon=.*|Icon=$id|" "$lib/data/$id.desktop" \
  > "$root/usr/share/applications/$id.desktop"
rm "$lib/data/$id.desktop"
cp "$lib/data/note_duo.png" "$root/usr/share/icons/hicolor/512x512/apps/$id.png"
install -m 755 "$APP/linux/runner/start.sh" "$root/usr/bin/note-duo"
bash "$ROOT/scripts/finish-bundle.sh" "$lib" "$target" --packaged

# What the program and its libraries link (GTK, WebKitGTK, libsecret, GStreamer…), as this system's
# packages name them. The libraries beside the program are its own: no package has them.
printf 'Source: note-duo\n\nPackage: note-duo\nArchitecture: any\n' > "$work/debian/control"
linked=("$lib/note_duo")
for file in "$lib"/lib/*.so; do
  [[ "$(basename "$file")" == libapp.so ]] || linked+=("$file")
done
depends="$(cd "$work" && dpkg-shlibdeps --ignore-missing-info -l"$lib/lib" -O "${linked[@]}" |
  sed -n 's/^shlibs:Depends=//p')"
[[ -n "$depends" ]] || { echo "dpkg-shlibdeps found no libraries." >&2; exit 1; }

cat > "$root/DEBIAN/control" <<CONTROL
Package: note-duo
Version: $VERSION
Architecture: $arch
Maintainer: ${MAINTAINER:-Note Duo}
Installed-Size: $(du -sk "$root/usr" | cut -f1)
Section: editors
Priority: optional
Depends: $depends
Recommends: gnome-keyring | kwalletmanager, xdg-desktop-portal-gtk | xdg-desktop-portal-backend, xdg-user-dirs, xdg-utils, gstreamer1.0-plugins-good, gstreamer1.0-libav, pulseaudio-utils, ffmpeg
Description: Notes, canvases, to-dos and a calendar in a folder of Markdown files (experimental)
CONTROL
chmod -R u=rwX,go=rX "$root"
dpkg-deb --root-owner-group --build "$root" "$out/$name.deb"
rm -rf "${work:?}"
echo "$out/$name.deb"
echo "$out/$name.tar.gz"
