// ignore_for_file: avoid_print
// What counting a download's objects costs (they come in 64 KB pieces):
// dart compile exe benchmark/pack_counter_benchmark.dart -o build/pack_bench && build/pack_bench
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:sync/src/git/git_dart/pack_counter.dart';

void main() {
  final random = Random(1);
  final words = [for (var i = 0; i < 3000; i++) String.fromCharCodes([for (var n = 0; n < 2 + i % 9; n++) 97 + random.nextInt(26)])];
  List<int> note() => utf8.encode([for (var i = 0; i < 400; i++) words[random.nextInt(3000)]].join(' '));
  List<int> picture() => [for (var i = 0; i < 400000; i++) random.nextInt(256)];
  for (final (name, count, make) in [('notes', 20000, note), ('pictures', 80, picture)]) {
    final out = BytesBuilder()..add([80, 65, 67, 75, 0, 0, 0, 2, count >> 24, count >> 16 & 255, count >> 8 & 255, count & 255]);
    for (var i = 0; i < count; i++) {
      final content = make();
      var size = content.length >> 4;
      out.addByte(0x30 | content.length & 15 | 0x80);
      while (size > 0) {
        out.addByte(size & 0x7f | (size > 127 ? 0x80 : 0));
        size >>= 7;
      }
      out.add(zlib.encode(content));
    }
    out.add(Uint8List(20));
    final pack = out.takeBytes(), counter = PackCounter(), watch = Stopwatch()..start();
    for (var at = 0; at < pack.length; at += 65536) {
      counter.add(Uint8List.sublistView(pack, at, min(at + 65536, pack.length)));
    }
    final mb = pack.length / 1e6, ms = watch.elapsedMilliseconds;
    print('$name: ${mb.toStringAsFixed(0)} MB in $ms ms (${(mb * 1000 / max(1, ms)).toStringAsFixed(0)} MB/s), ${counter.fraction}');
  }
}
