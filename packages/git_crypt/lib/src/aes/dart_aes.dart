import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import 'aes_ctr.dart';

/// AES in Dart (pointycastle), for a system without its own.
final class DartAes implements AesCtr {
  const DartAes();

  @override
  void apply(Uint8List key, Uint8List nonce, Uint8List data) {
    final aes = AESEngine()..init(true, KeyParameter(key));
    final counter = Uint8List(16)..setRange(0, 12, nonce);
    final number = ByteData.sublistView(counter);
    final stream = Uint8List(16);
    for (var block = 0, at = 0; at < data.length; block++, at += 16) {
      number.setUint32(12, block);
      aes.processBlock(counter, 0, stream, 0);
      final n = math.min(16, data.length - at);
      for (var i = 0; i < n; i++) {
        data[at + i] ^= stream[i];
      }
    }
  }
}
