#!/bin/zsh
# Line coverage of the tests (internal 1255): every package's and tool's tests, then the app's
# widget tests, each writing an lcov file in build/coverage/; then a table per package and the
# least covered files (scripts/coverage_report.py). Slow (the app's suite in debug mode).
# Usage: scripts/coverage.sh [package… | app]      e.g. scripts/coverage.sh caldav terminal_pty
set -euo pipefail
source "$(dirname "$0")/lib.sh"
check_flutter
cd "$ROOT"
flutter pub get >/dev/null || flutter pub get
out="$ROOT/build/coverage"
mkdir -p "$out"

wanted() { (( $# == 0 )) || (( ${@[(Ie)$name]} )); }
for dir in packages/*(/) tool/*(/) app; do
  name=${dir:t}
  wanted "$@" || continue
  tests=( $dir/test/**/*_test.dart(N) )
  (( ${#tests} )) || continue
  echo "… $name"
  rm -f "$out/$name.info"
  if grep -q 'sdk: flutter' "$dir/pubspec.yaml"; then
    (cd "$dir" && flutter test --coverage --coverage-path "$out/$name.info" --reporter failures-only) || true
  else
    (cd "$dir" && dart test --coverage-path="$out/$name.info" --reporter failures-only) || true
  fi
done
python3 -I "$ROOT/scripts/coverage_report.py" "$out"/*.info(N)
