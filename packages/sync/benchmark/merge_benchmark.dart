// Timing of the text merge on a long note: 2,000 lines (~100 KB, some accents and emoji), each
// side editing 20 places, plus a side that rewrote half the note (word diff gives up → lines).
// Run AOT:
//   dart compile exe benchmark/merge_benchmark.dart -o build/bench && build/bench
// ignore_for_file: avoid_print
import 'dart:math';

import 'package:sync/sync.dart';

void main() {
  final r = Random(1);
  const words = ['note', 'città', 'sync', 'merge', 'the', 'and', 'Duo', '[[link]]', '#tag', '🎉', 'with', '**bold**'];
  String line(int i) => '${i % 50 == 0 ? '## ' : '- '}${List.generate(8, (_) => words[r.nextInt(words.length)]).join(' ')} $i\n';
  final base = [for (var i = 0; i < 2000; i++) line(i)];
  List<String> edited(String tag, int from) {
    final out = [...base];
    for (var k = 0; k < 20; k++) {
      final i = from + k * 50;
      out[i] = out[i].replaceFirst(' ', ' $tag ');
    }
    return out;
  }

  final b = base.join(), o = edited('ours', 3).join(), t = edited('theirs', 27).join();
  final rewrite = [for (var i = 0; i < 2000; i++) i < 1000 ? line(i) : base[i]].join();
  print('note: ${b.length} UTF-16 units, ${base.length} lines');

  void time(String label, Object? Function() body, {int runs = 20}) {
    body();
    final sw = Stopwatch()..start();
    for (var i = 0; i < runs; i++) {
      body();
    }
    print('$label: ${(sw.elapsedMicroseconds / runs / 1000).toStringAsFixed(2)} ms');
  }

  time('tokenize words', () => TokenDiff.tokenize(b, DiffGranularity.words));
  time('tokenize lines', () => TokenDiff.tokenize(b, DiffGranularity.lines));
  time('merge, 20 + 20 edits', () => TextMerge.merge(base: b, ours: o, theirs: t));
  time('merge, half rewritten (falls back to lines)', () => TextMerge.merge(base: b, ours: rewrite, theirs: t), runs: 5);
  time('edits, 20 places', () => TextMerge.edits(b, o));
  time('union', () => TextMerge.union(o, t));
  final m = TextMerge.merge(base: b, ours: o, theirs: t);
  print('clean: ${m.isClean}');
}
