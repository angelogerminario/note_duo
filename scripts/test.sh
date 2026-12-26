#!/bin/zsh
# The workspace's tests, fast (tool/test_runner, internal 1297): the analyzer, the layer check, the
# pure packages and the Flutter tests (the app's, duo_ui's), all at once, and only what changed
# since it last passed. The everyday loop; before a merge, and in CI, `--all`.
# Usage: scripts/test.sh [--all] [word…]     e.g. scripts/test.sh calendar/fold sync
#        scripts/test.sh --help              every option
set -euo pipefail
cd "$(dirname "$0")/.."
want="$(<.flutter-version)"
config=.dart_tool/package_config.json
newer=( pubspec.yaml {app,packages/*,tool/*}/pubspec.yaml(N) )
if [[ ! -f $config ]] || [[ -n "$(find $newer pubspec.lock -newer $config 2>/dev/null)" ]]; then
  flutter pub get >/dev/null || flutter pub get
  touch $config
fi
flutter="$(sed -n 's|.*"flutterRoot": *"file://\([^"]*\)".*|\1|p' $config)"
have="$(sed -n 's/.*"frameworkVersion": *"\([^"]*\)".*/\1/p' "$flutter/bin/cache/flutter.version.json")"
if [[ "$have" != "$want" ]]; then
  echo "Flutter ${have:-?} is installed but .flutter-version pins $want." >&2
  exit 1
fi
runner=build/test_runner/runner
if [[ ! -x $runner ]] || [[ -n "$(find tool/test_runner/{bin,lib} pubspec.lock .flutter-version -newer $runner)" ]]; then
  mkdir -p build/test_runner
  "$flutter/bin/dart" compile exe tool/test_runner/bin/test_runner.dart -o $runner >/dev/null
fi
exec $runner "$@"
