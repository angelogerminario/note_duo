#!/bin/bash
# The editor's Markdown against the CommonMark spec (0.31.2) and GFM's extension examples
# (0.29), with the spec's own runner and HTML normalizer. Prints the pass counts per section
# and writes every failure to build/commonmark/report.md.
#
#   scripts/commonmark-check.sh            the table per section
#   scripts/commonmark-check.sh --official also the spec's own runner (spec_tests.py), unmodified
#
# The spec files are downloaded once into build/commonmark/ (pinned versions, checked by
# sha256). packages/obsidian_md/tool/spec_html.dart turns a note into the HTML of what the
# editor shows; it is compiled ahead of time (the runner starts it once per example).
set -euo pipefail
cd "$(dirname "$0")/.."
DIR=build/commonmark
mkdir -p "$DIR"

fetch() { # url file sha256
  if [ ! -f "$DIR/$2" ] || ! echo "$3  $DIR/$2" | shasum -a 256 -c --status; then
    curl -sSfL -o "$DIR/$2" "$1"
    echo "$3  $DIR/$2" | shasum -a 256 -c --status || { echo "$2: checksum mismatch" >&2; exit 1; }
  fi
}
CM=https://raw.githubusercontent.com/commonmark/commonmark-spec/0.31.2
fetch https://spec.commonmark.org/0.31.2/spec.json spec.json \
  d431b29d97b6f73e69d547109cf5081578fac931e72afe95639ebe766c1b2a20
fetch $CM/spec.txt spec.txt 257c41ad946f7a1414a499aca402a1aa8fdac3678532266611348c1cf54f4b80
fetch $CM/test/normalize.py normalize.py 6fb1dac11284c1ec9e527aaa9a03b02e53d6f64be0034315f2e6a32de7f3a034
fetch $CM/test/spec_tests.py spec_tests.py 9db1ea4a3ee79c5ec74eebc09c5985eb252427e8d9d19ef45e5cc3f2ae410855
fetch $CM/test/cmark.py cmark.py 29c6a26f17c0203dfc2a190bdeae935021b754555711a1bf5a1db633cb6477fc
fetch https://raw.githubusercontent.com/github/cmark-gfm/0.29.0.gfm.13/test/spec.txt gfm_spec.txt \
  7d8e5814befec287ac116786d81ff14e0adc9b13295b4494649e995408fd871c

(cd packages/obsidian_md && dart compile exe tool/spec_html.dart -o "../../$DIR/spec_html" >/dev/null)

python3 -E -s scripts/commonmark_report.py "$DIR" "$DIR/spec_html" "$DIR/report.md"
if [ "${1:-}" = --official ]; then
  echo
  echo "The spec's own runner:"
  python3 -E -s "$DIR/spec_tests.py" --spec "$DIR/spec.txt" --program "$DIR/spec_html" | tail -1 || true
fi
