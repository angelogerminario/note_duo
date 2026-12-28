#!/bin/zsh
# The Android app for others, signed with its own key: an APK to download, and the bundle (.aab) for Google
# Play. Into app/build/android/packages/. Puts nothing online.
# Built from the last commit, in a folder of its own: an app keeps the path it was built at, and a home folder's
# has the user's name in it.
# Needs ANDROID_KEY (scripts/android-key.sh makes the key), and the Android SDK.
# Usage: scripts/package-android.sh
set -euo pipefail
source "$(dirname "$0")/lib.sh"
fail() { echo "package-android: $*" >&2; exit 1; }
key="$(local_env ANDROID_KEY)"
[[ -n "$key" ]] || fail "no key: scripts/android-key.sh makes one, its line goes in scripts/local.env"
sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
tools=("$sdk"/build-tools/*(Nn))
(( $#tools )) || fail "no Android SDK in $sdk"
out="$APP/build/android/packages"
name="note-duo_${VERSION}_android"
apk="$out/$name-arm64.apk" bundle="$out/$name-play.aab"
mkdir -p "$out"

# The certificate of the key, without its colons and in lower case, as apksigner writes it.
value() { sed -n "s/^$1=//p" "$key"; }
export KEY_PASSWORD="$(value storePassword)"
store="$(cd "$(dirname "$key")" && realpath "$(value storeFile)")"
wanted="$(keytool -list -v -keystore "$store" -alias "$(value keyAlias)" -storepass:env KEY_PASSWORD |
  sed -n 's/.*SHA256: *//p' | head -1 | tr -d ':' | tr 'A-F' 'a-f')"
unset KEY_PASSWORD
[[ -n "$wanted" ]] || fail "can't read the key"

[[ -z "$(git -C "$ROOT" status --porcelain)" ]] || fail "commit the changes first"
[[ ! -e /tmp/note-duo-build ]] || fail "/tmp/note-duo-build is there from a build that stopped: delete it first"
trap 'rm -rf /tmp/note-duo-build' EXIT
git clone --quiet --shared "$ROOT" /tmp/note-duo-build
built=/tmp/note-duo-build/${APP:t}/build/app/outputs
export ANDROID_KEY="${key:A}"
(cd /tmp/note-duo-build && flutter pub get >/dev/null)
/tmp/note-duo-build/scripts/build-app.sh android
cp "$built/flutter-apk/app-release.apk" "$apk"
/tmp/note-duo-build/scripts/build-app.sh android-play
cp "$built/bundle/release/app-release.aab" "$bundle"

# What was made is looked at, not what should have been.
signer="$("${tools[-1]}/apksigner" verify --print-certs "$apk" | sed -n 's/.*certificate SHA-256 digest: *//p')"
[[ "$signer" == "$wanted" ]] || fail "${apk:t} is signed with another key"
signer="$(keytool -printcert -jarfile "$bundle" | sed -n 's/.*SHA256: *//p' | head -1 | tr -d ':' | tr 'A-F' 'a-f')"
[[ "$signer" == "$wanted" ]] || fail "${bundle:t} is signed with another key"
about="$("${tools[-1]}/aapt2" dump badging "$apk")"
[[ "$about" == *"versionName='$VERSION'"* ]] || fail "${apk:t} is not $VERSION"
[[ "$about" != *application-debuggable* ]] || fail "${apk:t} is a debug build"
for file in "$apk" "$bundle"; do
  [[ "$(unzip -p "$file" | grep -acF -- "$HOME" || true)" == 0 ]] || fail "${file:t} has this computer's paths in it"
done
echo "$about" | grep -E '^(package|targetSdkVersion|minSdkVersion|sdkVersion|native-code)'
ls -l "$apk" "$bundle"
echo "Nothing is online yet."
