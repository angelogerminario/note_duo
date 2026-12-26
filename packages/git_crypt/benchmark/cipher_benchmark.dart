// Encryption throughput on a 4 MB file and a 2 KB note. Run AOT:
//   mkdir -p build && dart compile exe benchmark/cipher_benchmark.dart -o build/bench && build/bench
// ignore_for_file: avoid_print
import 'dart:typed_data';

import 'package:git_crypt/git_crypt.dart';

void main() {
  final key = GitCryptKey.generate();
  for (final size in [4 << 20, 2048]) {
    final plain = Uint8List.fromList([for (var i = 0; i < size; i++) (i * 31 + 7) & 0xFF]);
    final runs = size > 1 << 20 ? 5 : 2000;
    late Uint8List data;
    final encrypt = Stopwatch()..start();
    for (var i = 0; i < runs; i++) {
      data = GitCrypt.encrypt(plain, key);
    }
    encrypt.stop();
    final decrypt = Stopwatch()..start();
    for (var i = 0; i < runs; i++) {
      GitCrypt.decrypt(data, key);
    }
    decrypt.stop();
    double mbps(Stopwatch w) => size * runs / w.elapsedMicroseconds;
    print('${size >= 1 << 20 ? '${size >> 20} MB' : '$size B'}: encrypt ${mbps(encrypt).toStringAsFixed(1)} MB/s '
        '(${(encrypt.elapsedMicroseconds / runs / 1000).toStringAsFixed(2)} ms), '
        'decrypt ${mbps(decrypt).toStringAsFixed(1)} MB/s');
  }
  final derive = Stopwatch()..start();
  for (var i = 0; i < 100; i++) {
    RecoveryPhrase.generate().key;
  }
  print('phrase → key: ${(derive.elapsedMicroseconds / 100 / 1000).toStringAsFixed(2)} ms');
}
