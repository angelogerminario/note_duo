import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'aes/aes_ctr.dart';
import 'aes/dart_aes.dart';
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
// off the UI isolate. The AES is the system's own where it has one (aes/, internal 1948).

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

  /// Whether files go through the system's AES here (else Dart's).
  static bool get usesSystemAes => _system != null;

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

  /// AES-256-CTR of `input[from…]` into `out[at…]`, by the system's AES or Dart's.
  static void _ctr(List<int> input, int from, Uint8List key, List<int> nonce, Uint8List out, int at) {
    final data = Uint8List.sublistView(out, at), start = Uint8List.fromList(nonce);
    data.setRange(0, data.length, input, from);
    // Few bytes aren't worth asking the system.
    final aes = data.length < 256 ? null : _system;
    if (aes != null) {
      try {
        return aes.apply(key, start, data);
      } on Object {
        // Partly done, maybe: from the start, by Dart's.
        data.setRange(0, data.length, input, from);
      }
    }
    const DartAes().apply(key, start, data);
  }
}

/// Each isolate finds its own.
final AesCtr? _system = systemAes();
