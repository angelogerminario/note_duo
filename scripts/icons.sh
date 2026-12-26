#!/bin/zsh
# Usage: scripts/icons.sh — renders Note Duo's icon (app/icon/NoteDuo.icon, Icon Composer) into
# the pictures the other platforms take (app/icon/README.md), then copies them into the
# platform folders that exist (app/android, app/windows, app/linux). iOS and macOS use the
# .icon itself (both Xcode projects, ASSETCATALOG_COMPILER_APPICON_NAME = NoteDuo).
# Needs Xcode (Icon Composer's ictool) and ImageMagick (`magick`).
set -euo pipefail
cd "$(dirname "$0")/.."

ictool="/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
mkdir -p build/icons
"$ictool" app/icon/NoteDuo.icon --export-image --output-file build/icons/icon-1024.png \
  --platform iOS --rendition Default --width 1024 --height 1024 --scale 1 >/dev/null

# Android before 8 (no adaptive icon): the picture, at each density.
for density size in mdpi 48 hdpi 72 xhdpi 96 xxhdpi 144 xxxhdpi 192; do
  mkdir -p app/icon/android/res/mipmap-$density
  magick build/icons/icon-1024.png -filter Lanczos -resize ${size}x${size} \
    app/icon/android/res/mipmap-$density/ic_launcher.png
done
# Windows: one .ico with the sizes Explorer and the taskbar ask for.
magick build/icons/icon-1024.png -define icon:auto-resize=256,128,64,48,32,24,16 \
  app/icon/windows/app_icon.ico
# Linux: a 512 px picture for the window and the .desktop entry.
magick build/icons/icon-1024.png -filter Lanczos -resize 512x512 app/icon/linux/note_duo.png

if [[ -d app/android/app/src/main/res ]]; then
  cp -R app/icon/android/res/ app/android/app/src/main/res/
  echo "Android: app/android/app/src/main/res"
fi
if [[ -d app/windows/runner/resources ]]; then
  cp app/icon/windows/app_icon.ico app/windows/runner/resources/app_icon.ico
  echo "Windows: app/windows/runner/resources/app_icon.ico"
fi
if [[ -d app/linux ]]; then
  cp app/icon/linux/note_duo.png app/linux/note_duo.png
  echo "Linux: app/linux/note_duo.png"
fi
echo "Icons rendered in app/icon."
