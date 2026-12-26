#!/bin/zsh
# App tests: widget tests on the host (every one, through scripts/test.sh), then integration tests
# on the simulator.
# Simulator only — never against a real vault.
# Usage: scripts/test-ui.sh [flutter test options…]: `--plain-name calendar` runs one flow (its group
# in integration_test/app_test.dart, every flow in one build, internal 1023). SIM_ID=… picks another
# simulator; WIDGET=0 skips the widget tests.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
check_flutter
cd "$APP"
[[ "${WIDGET:-1}" == 0 ]] || "$ROOT/scripts/test.sh" --all --only-app
[[ -n "$SIM_ID" ]] || { echo "No simulator: set SIM_ID, or a line SIM_ID=… in scripts/local.env." >&2; exit 1; }
xcrun simctl boot "$SIM_ID" 2>/dev/null || true
flutter test integration_test/app_test.dart -d "$SIM_ID" "$@"
