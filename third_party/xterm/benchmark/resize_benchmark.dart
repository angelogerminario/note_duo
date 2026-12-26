// What one step of dragging the panel's handle costs with a full scrollback:
// dart compile exe benchmark/resize_benchmark.dart -o build/bench && build/bench
import 'package:xterm/core.dart';

void main() {
  for (final lines in [1000, 10000]) {
    final t = Terminal(maxLines: lines)..resize(120, 50);
    final watch = Stopwatch()..start();
    for (var i = 0; i < lines + 500; i++) {
      t.write('\x1b[32m$i\x1b[0m ${'some words of output ' * (i % 9)}\r\n');
    }
    print('$lines lines written in ${watch.elapsedMilliseconds} ms');
    final times = <int>[];
    for (var round = 0; round < 3; round++) {
      for (var w = 120; w > 40; w--) {
        watch.reset();
        t.resize(w, 50);
        times.add(watch.elapsedMicroseconds);
      }
      for (var w = 40; w < 120; w++) {
        watch.reset();
        t.resize(w, 50);
        times.add(watch.elapsedMicroseconds);
      }
    }
    times.sort();
    String ms(int us) => (us / 1000).toStringAsFixed(1);
    print('one step: median ${ms(times[times.length ~/ 2])} ms, 95% ${ms(times[times.length * 95 ~/ 100])} ms, '
        'worst ${ms(times.last)} ms');
  }
}
