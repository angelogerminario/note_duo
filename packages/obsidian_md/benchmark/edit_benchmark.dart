// AOT timing of one key in the middle of a note: the blocks split again around it and the footnotes
// numbered again, against the whole note's.
// dart compile exe benchmark/edit_benchmark.dart -o build/bench && build/bench
import 'dart:io';

import 'package:obsidian_md/mock_vault.dart';
import 'package:obsidian_md/obsidian_md.dart';

void main() {
  final notes = [for (final m in mockVault(count: 3000)) m.text.substring(frontmatterEnd(m.text) ?? 0)];
  for (final lines in [435, 1010, 5062, 10173]) {
    final b = StringBuffer();
    var n = 0;
    for (final note in notes) {
      if (n >= lines) break;
      b.write('${note.trimRight()}\n\n');
      n += '\n'.allMatches(note).length + 1;
    }
    var text = '$b', blocks = splitBlocks(text);
    Footnotes.of(blocks);
    final whole = <int>[], again = <int>[], notesAgain = <int>[];
    final watch = Stopwatch()..start();
    for (var i = 0; i < 120; i++) {
      final at = text.length ~/ 2;
      final next = text.replaceRange(at, at, 'x');
      watch.reset();
      splitBlocks(next);
      whole.add(watch.elapsedMicroseconds);
      watch.reset();
      blocks = resplitBlocks(next, blocks, from: at, removed: 0, inserted: 1);
      again.add(watch.elapsedMicroseconds);
      watch.reset();
      Footnotes.of(blocks);
      notesAgain.add(watch.elapsedMicroseconds);
      text = next;
    }
    stdout.writeln('$n lines, ${blocks.length} blocks: whole split ${_median(whole)} ms, '
        'around the edit ${_median(again)} ms, footnotes ${_median(notesAgain)} ms');
  }
}

String _median(List<int> micros) => ((micros..sort())[micros.length ~/ 2] / 1000).toStringAsFixed(2);
