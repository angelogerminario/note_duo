import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// [length] bytes from the system's secure random source.
Uint8List randomBytes(int length) {
  final random = Random.secure();
  final out = Uint8List(length);
  for (var i = 0; i < length; i++) {
    out[i] = random.nextInt(256);
  }
  return out;
}

String hexOf(List<int> bytes) {
  final out = StringBuffer();
  for (final b in bytes) {
    out.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}

bool bytesEqual(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Compares the first [length] bytes without stopping early (no timing hint about where they
/// differ).
bool constantTimeEquals(List<int> a, List<int> b, int length) {
  var diff = 0;
  for (var i = 0; i < length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

/// HKDF with HMAC-SHA256 (RFC 5869): extract with [salt], expand with [info] to [length] bytes.
Uint8List hkdfSha256({required List<int> ikm, required List<int> salt, required List<int> info, required int length}) {
  if (length > 255 * 32) throw ArgumentError.value(length, 'length', 'at most 8160 bytes');
  final prk = Hmac(sha256, salt).convert(ikm).bytes;
  final out = BytesBuilder(copy: false);
  var previous = const <int>[];
  for (var i = 1; out.length < length; i++) {
    previous = Hmac(sha256, prk).convert([...previous, ...info, i]).bytes;
    out.add(previous);
  }
  return Uint8List.sublistView(out.takeBytes(), 0, length);
}
