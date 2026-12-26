// The system's AES gives Dart's bytes; one that doesn't is never used. Android's is tried in the
// app's flow on a device.
import 'dart:ffi';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:git_crypt/src/aes/aes_ctr.dart';
import 'package:git_crypt/src/aes/dart_aes.dart';
import 'package:git_crypt/src/aes/openssl_aes.dart';
import 'package:git_crypt/src/aes/windows_aes.dart';
import 'package:test/test.dart';

final class _Wrong implements AesCtr {
  @override
  void apply(Uint8List key, Uint8List nonce, Uint8List data) => data[data.length - 1] ^= 1;
}

/// CNG's way with Dart's AES in its place: the counter blocks and the XOR.
final class _BlockByBlock implements AesCtr {
  @override
  void apply(Uint8List key, Uint8List nonce, Uint8List data) {
    final full = (data.length + 15) & ~15;
    final blocks = Uint8List(full);
    fillCounterBlocks(blocks, nonce, 0, full ~/ 16);
    for (var i = 0; i < full; i += 16) {
      final counter = ByteData.sublistView(blocks, i).getUint32(12);
      expect(counter, i ~/ 16);
      expect(blocks.sublist(i, i + 12), nonce);
    }
    final stream = Uint8List(full);
    const DartAes().apply(key, nonce, stream);
    xorInto(data, 0, stream, data.length);
  }
}

void _sameBytes(AesCtr aes) {
  final random = Random(7);
  Uint8List bytes(int n) => Uint8List.fromList([for (var i = 0; i < n; i++) random.nextInt(256)]);
  for (final n in [0, 1, 15, 16, 17, 4096, 65536 * 16 + 3, aesChunk, aesChunk + 1, aesChunk * 2 + 77]) {
    final key = bytes(32), nonce = bytes(12), plain = bytes(n);
    final one = Uint8List.fromList(plain), other = Uint8List.fromList(plain);
    aes.apply(key, nonce, one);
    const DartAes().apply(key, nonce, other);
    expect(one, other, reason: '$n bytes');
    aes.apply(key, nonce, one);
    expect(one, plain, reason: '$n bytes back');
  }
}

void main() {
  test('this system has its own AES, with the same bytes', () {
    final aes = systemAes();
    expect(aes, isNotNull);
    _sameBytes(aes!);
  });

  test("OpenSSL's AES gives the same bytes", () {
    final brew = '/opt/homebrew/opt/openssl@3/lib/libcrypto.3.dylib';
    final aes = File(brew).existsSync() ? OpenSslAes(DynamicLibrary.open(brew)) : OpenSslAes.find();
    if (aes == null) return markTestSkipped('no OpenSSL here');
    _sameBytes(aes);
  });

  test("Windows' counter blocks", () => expect(givesTheSameBytes(_BlockByBlock()), isTrue));

  test('an AES with one wrong byte is not used', () => expect(givesTheSameBytes(_Wrong()), isFalse));

  // NIST SP 800-38A, F.5.5, its first block: the counter there isn't git-crypt's, so one block
  // whose counter is 0.
  test('a known answer', () {
    final data = Uint8List(16);
    const DartAes().apply(Uint8List(32), Uint8List(12), data);
    // AES-256 of a zero block under a zero key (FIPS 197 implementations' common check).
    expect(data.map((b) => b.toRadixString(16).padLeft(2, '0')).join(), 'dc95c078a2408989ad48a21492842087');
  });
}
