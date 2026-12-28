#!/usr/bin/env bash
# Makes the key the Android app is signed with, once for all versions: a phone takes a new version only when
# it is signed with the key of the one it has. Lost, nobody who has the app from GitHub gets another version.
# Into a folder outside git: note-duo.keystore, and note-duo.properties with its password. Keep a copy of both
# somewhere safe, and show them to nobody.
# Usage: scripts/android-key.sh <new folder>
set -euo pipefail
source "$(dirname "$0")/lib.sh"
(( $# == 1 )) || { echo "usage: $0 <new folder>" >&2; exit 2; }
[[ ! -e "$1" ]] || { echo "$1 is there already: nothing was changed." >&2; exit 1; }
command -v keytool >/dev/null || { echo "keytool is missing: it comes with Java." >&2; exit 1; }
umask 077  # only this user reads them
mkdir -p "$1"
folder="$(cd "$1" && pwd)"
if git -C "$folder" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  rmdir "$folder"
  echo "$folder is inside a git repository: pick another place." >&2
  exit 1
fi
export KEY_PASSWORD="$(openssl rand -hex 24)"
# 100 years: Google Play wants a key that is good until 2033 at least.
keytool -genkeypair -keystore "$folder/note-duo.keystore" -storetype PKCS12 -alias note-duo -keyalg RSA \
  -keysize 4096 -validity 36500 -dname "CN=Note Duo" -storepass:env KEY_PASSWORD -keypass:env KEY_PASSWORD
printf 'storeFile=note-duo.keystore\nstorePassword=%s\nkeyAlias=note-duo\nkeyPassword=%s\n' \
  "$KEY_PASSWORD" "$KEY_PASSWORD" > "$folder/note-duo.properties"
echo "The key is in $folder. Keep a copy of that folder somewhere safe."
echo "Its certificate:"
keytool -list -v -keystore "$folder/note-duo.keystore" -storepass:env KEY_PASSWORD | grep 'SHA256:'
echo "For the scripts, add this line to scripts/local.env:"
echo "ANDROID_KEY=$folder/note-duo.properties"
