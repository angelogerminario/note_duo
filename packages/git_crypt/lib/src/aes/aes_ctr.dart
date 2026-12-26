import 'dart:io';
import 'dart:typed_data';

import 'android_aes.dart';
import 'apple_aes.dart';
import 'dart_aes.dart';
import 'openssl_aes.dart';
import 'windows_aes.dart';

/// AES-256-CTR as git-crypt runs it: block i of the stream is `nonce · i` (12 bytes, then a
/// big-endian 32-bit counter from 0), encrypted.
abstract interface class AesCtr {
  /// XORs [data] with the stream in place: the same call encrypts and decrypts.
  void apply(Uint8List key, Uint8List nonce, Uint8List data);
}

/// The system's own AES, many times faster than Dart's (internal 1948), or null where there is
/// none, or where it doesn't give Dart's bytes: a note written wrong can't be read again.
AesCtr? systemAes() {
  try {
    final aes = _forThisSystem();
    return aes != null && givesTheSameBytes(aes) ? aes : null;
  } on Object {
    return null;
  }
}

AesCtr? _forThisSystem() {
  if (Platform.isMacOS || Platform.isIOS) return AppleAes();
  if (Platform.isWindows) return WindowsAes();
  if (Platform.isAndroid) return AndroidAes();
  if (Platform.isLinux) return OpenSslAes.find();
  return null;
}

/// Whether [aes] matches [DartAes], over more than 256 blocks (the counter's second byte) and an
/// end inside a block.
bool givesTheSameBytes(AesCtr aes) {
  final key = Uint8List.fromList([for (var i = 0; i < 32; i++) i * 7 + 1]);
  final nonce = Uint8List.fromList([for (var i = 0; i < 12; i++) 255 - i]);
  final one = Uint8List.fromList([for (var i = 0; i < 4200 + 5; i++) i * 31 & 0xFF]);
  final other = Uint8List.fromList(one);
  aes.apply(key, nonce, one);
  const DartAes().apply(key, nonce, other);
  for (var i = 0; i < one.length; i++) {
    if (one[i] != other[i]) return false;
  }
  return true;
}

/// How much goes to the system at once.
const aesChunk = 1 << 20;
