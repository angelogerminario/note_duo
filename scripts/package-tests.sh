#!/usr/bin/env bash
# The packages' tests on any system (bash, so Windows' Git Bash too): what
# scripts/test-core.sh does on the Mac, without the layer check and the analyzer.
# Usage: bash scripts/package-tests.sh [package…]
set -uo pipefail
cd "$(dirname "$0")/.."
failed=()
for dir in packages/*/ tool/*/; do
  name="$(basename "$dir")"
  if (( $# )) && [[ " $* " != *" $name "* ]]; then continue; fi
  [[ -d "$dir/test" ]] || continue
  runner=(dart test)
  grep -q 'sdk: flutter' "$dir/pubspec.yaml" && runner=(flutter test)
  echo "== $name"
  (cd "$dir" && "${runner[@]}" --reporter failures-only)
  code=$?
  # 79: none of its tests are for this system.
  (( code == 0 || code == 79 )) || failed+=("$name")
done
if (( ${#failed[@]} )); then
  echo "FAILED: ${failed[*]}"
  exit 1
fi
echo "All green."
