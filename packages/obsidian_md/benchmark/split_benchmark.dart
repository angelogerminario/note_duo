// AOT timing of the block splitter, the inline parser over every line and metadata extraction
// (target: split 2k lines < 5 ms on a Mac).
// dart compile exe benchmark/split_benchmark.dart -o build/bench && build/bench
import 'dart:io';

import 'package:obsidian_md/obsidian_md.dart';

void main() {
  final note = File('test/fixtures/Welcome.md').readAsStringSync();
  for (final copies in [40, 60]) {
    final text = List.filled(copies, note).join('\n');
    final lines = '\n'.allMatches(text).length;
    final blocks = splitBlocks(text);
    void inlines() {
      var offset = 0;
      for (final b in blocks) {
        if (!b.kind.isWhole) parseInline(text, offset + b.prefixLength, offset + b.contentEnd);
        offset += b.source.length;
      }
    }

    final split = _time(() => splitBlocks(text));
    final inline = _time(inlines);
    final metadata = _time(() => extractMetadata(text, blocks));
    stdout.writeln('$lines lines: split ${split.toStringAsFixed(2)} ms, '
        'inlines of every line ${inline.toStringAsFixed(2)} ms, '
        'metadata (inlines included) ${metadata.toStringAsFixed(2)} ms');
  }
}

/// Milliseconds per run, after a warm-up.
double _time(void Function() body) {
  for (var n = 0; n < 20; n++) {
    body();
  }
  final watch = Stopwatch()..start();
  const runs = 100;
  for (var n = 0; n < runs; n++) {
    body();
  }
  return watch.elapsedMicroseconds / runs / 1000;
}
