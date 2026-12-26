#!/bin/zsh
# Build and launch the macOS app (quits a running copy first). MODE as in build-app.sh.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
"$ROOT/scripts/build-app.sh" mac
mode="${MODE:-debug}"
BUILT=( "$APP/build/macos/Build/Products/${(C)mode}"/*.app(N) )
NAME="${BUILT[1]:t:r}"
pkill -x "$NAME" 2>/dev/null && sleep 1 || true
open "${BUILT[1]}"
