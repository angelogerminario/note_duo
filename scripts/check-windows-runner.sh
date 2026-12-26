#!/usr/bin/env bash
# Compiles app/windows/runner (every .cpp and Runner.rc) on a Mac or Linux with mingw-w64
# (`brew install mingw-w64`) against the Flutter SDK's own headers: no linking, no plugins, nothing
# to run. It catches a mistake in the code; only Windows shows whether it works. The two warnings
# left out are the Flutter template's own code.
set -euo pipefail
cd "$(dirname "$0")/.."
command -v x86_64-w64-mingw32-g++ >/dev/null || { echo "mingw-w64 is missing: brew install mingw-w64" >&2; exit 1; }
flutter_bin="$(command -v flutter || echo "$HOME/development/flutter/bin/flutter")"
engine="$(cd "$(dirname "$(readlink -f "$flutter_bin")")/.." && pwd)/engine/src/flutter/shell/platform"
[[ -d "$engine" ]] || { echo "No engine headers at $engine" >&2; exit 1; }
out=build/windows_runner
mkdir -p "$out"
runner=app/windows/runner
for file in "$runner"/*.cpp; do
  x86_64-w64-mingw32-g++ -std=c++17 -c -Wall -Wextra -Wno-unused-parameter -Wno-cast-function-type -Werror -DUNICODE -D_UNICODE -DNOMINMAX \
    -isystem "$engine/windows/public" -isystem "$engine/common/public" \
    -isystem "$engine/common/client_wrapper/include" -isystem "$engine/common/client_wrapper/include/flutter" \
    -isystem "$engine/windows/client_wrapper/include" \
    -I "$runner" -I app/windows -I app/windows/flutter "$file" -o "$out/$(basename "$file" .cpp).o"
  echo "ok $(basename "$file")"
done
sed 's/\\\\/\//g' "$runner/Runner.rc" > "$out/Runner.rc"
x86_64-w64-mingw32-windres -I "$runner" -D FLUTTER_VERSION_MAJOR=1 -D FLUTTER_VERSION_MINOR=0 \
  -D FLUTTER_VERSION_PATCH=0 -D FLUTTER_VERSION_BUILD=1 "$out/Runner.rc" -O coff -o "$out/Runner.res"
echo "ok Runner.rc"
