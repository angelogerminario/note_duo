#!/bin/zsh
# The checks without the app's own tests: layer check (internal PLAN §5.3), the analyzer on the whole
# workspace, every package's and tool's tests (duo_ui's on the test engines), all run again whether
# they changed or not. Through scripts/test.sh (tool/test_runner, internal 1297).
# Usage: scripts/test-core.sh [package…]      e.g. scripts/test-core.sh obsidian_md vault
set -euo pipefail
exec "$(dirname "$0")/test.sh" --all --only-packages "$@"
