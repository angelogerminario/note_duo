import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

import 'bytes.dart';
import 'key.dart';

// git-crypt's file encryption, byte for byte (git-crypt commands.cpp clean / smudge, crypto.cpp):
//   "\0GITCRYPT\0" (10 bytes) · nonce (12 bytes) · AES-256-CTR(plaintext)
//   nonce = first 12 bytes of HMAC-SHA1(hmacKey, plaintext); CTR block = nonce · u32 BE counter
//   from 0.
// Deterministic: the same file always gives the same bytes (git stays incremental; the only
// thing it reveals is that two files are identical). Decrypting recomputes the HMAC and
// compares it with the nonce, so a modified file is refused rather than shown.
// Synchronous on purpose: git_dart's filter drivers are synchronous callbacks. Big files belong
// off the UI isolate.

enum GitCryptFailure {
  /// The HMAC doesn't match: wrong key, or the file was changed.
  tampered,

  /// More than CTR's 32-bit block counter covers (64 GiB).
  tooLarge,
}

final class GitCryptException implements Exception {
  const GitCryptException(this.failure);

  final GitCryptFailure failure;

  @override
  bool operator ==(Object other) => other is GitCryptException && other.failure == failure;
  @override
  int get hashCode => failure.hashCode;
  @override
  String toString() => switch (failure) {
        GitCryptFailure.tampered => 'GitCryptException: wrong key, or the file was changed',
        GitCryptFailure.tooLarge => 'GitCryptException: file too large to encrypt',
      };
}

abstract final class GitCrypt {
  /// `\0GITCRYPT\0`.
  static const header = [0, 0x47, 0x49, 0x54, 0x43, 0x52, 0x59, 0x50, 0x54, 0];
  static const nonceLength = 12;
  static const overhead = 10 + nonceLength;

  /// CTR's 32-bit block counter must not wrap.
  static const maxPlaintextLength = (1 << 32) * 16 - 1;

  /// Whether [data] starts with git-crypt's header (and is long enough to hold a nonce).
  static bool isEncrypted(List<int> data) {
    if (data.length < overhead) return false;
    for (var i = 0; i < header.length; i++) {
      if (data[i] != header[i]) return false;
    }
    return true;
  }

  static Uint8List encrypt(List<int> plaintext, GitCryptKey key) {
    if (plaintext.length > maxPlaintextLength) throw const GitCryptException(GitCryptFailure.tooLarge);
    final nonce = _mac(plaintext, key);
    final out = Uint8List(overhead + plaintext.length)
      ..setRange(0, header.length, header)
      ..setRange(header.length, overhead, nonce);
    _ctr(plaintext, 0, key.aesKey, nonce, out, overhead);
    return out;
  }

  /// Decrypts git-crypt data. Data without the header is returned unchanged (files from before
  /// encryption was turned on, like `git-crypt smudge`). Throws a [GitCryptException].
  static Uint8List decrypt(Uint8List data, GitCryptKey key) {
    if (!isEncrypted(data)) return data;
    final nonce = Uint8List.sublistView(data, header.length, overhead);
    final plaintext = Uint8List(data.length - overhead);
    _ctr(data, overhead, key.aesKey, nonce, plaintext, 0);
    if (!constantTimeEquals(_mac(plaintext, key), nonce, nonceLength)) {
      throw const GitCryptException(GitCryptFailure.tampered);
    }
    return plaintext;
  }

  /// Whether [key] decrypts [data] (an encrypted sample): how a stored key is matched to a vault.
  static bool canDecrypt(Uint8List data, GitCryptKey key) {
    if (!isEncrypted(data)) return false;
    try {
      decrypt(data, key);
      return true;
    } on GitCryptException {
      return false;
    }
  }

  static List<int> _mac(List<int> plaintext, GitCryptKey key) =>
      Hmac(sha1, key.hmacKey).convert(plaintext).bytes.sublist(0, nonceLength);

  /// AES-256-CTR of `input[from…]` into `out[at…]`: block i is encrypted `nonce · i` (big-endian),
  /// XORed with the input.
  static void _ctr(List<int> input, int from, Uint8List key, List<int> nonce, Uint8List out, int at) {
    final length = input.length - from;
    if (length <= 0) return;
    final aes = AESEngine()..init(true, KeyParameter(key));
    final counter = Uint8List(16)..setRange(0, nonceLength, nonce);
    final stream = Uint8List(16);
    for (var block = 0, offset = 0; offset < length; block++, offset += 16) {
      counter
        ..[12] = block >> 24 & 0xFF
        ..[13] = block >> 16 & 0xFF
        ..[14] = block >> 8 & 0xFF
        ..[15] = block & 0xFF;
      aes.processBlock(counter, 0, stream, 0);
      final n = math.min(16, length - offset);
      for (var i = 0; i < n; i++) {
        out[at + offset + i] = input[from + offset + i] ^ stream[i];
      }
    }
  }
}
