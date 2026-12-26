import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'bytes.dart';

// A git-crypt key: one AES-256 key + one 64-byte HMAC-SHA1 key, in git-crypt's own key file
// format (what `git-crypt export-key` writes and `git-crypt unlock <file>` reads).
//
// Format (git-crypt key.cpp, FORMAT_VERSION 2, all integers big-endian u32):
//   "\0GITCRYPTKEY" (12 bytes) · version 2 · header fields · entries
//   header field = id · length · bytes; id 0 ends the header; 1 = key name (≤ 128 bytes)
//   entry = fields until id 0: 1 = key version (length 4), 3 = AES key (32), 5 = HMAC key (64)
//   Unknown fields: odd ids are critical (refuse the file), even ids are skipped.
// Legacy files (before git-crypt 0.4) are the 96 raw key bytes with no header.
// Only key version 0 is used (git-crypt has no per-file key version yet).

enum KeyFileProblem {
  /// Not a key file, or a damaged one.
  malformed,

  /// A newer git-crypt format, or a field we must understand but don't.
  incompatible,

  /// A named key (`git-crypt init -k <name>`); only the default key is supported.
  namedKey,
}

final class GitCryptKeyFileException implements Exception {
  const GitCryptKeyFileException(this.problem, {this.keyName});

  final KeyFileProblem problem;

  /// The key's name, for [KeyFileProblem.namedKey].
  final String? keyName;

  @override
  bool operator ==(Object other) =>
      other is GitCryptKeyFileException && other.problem == problem && other.keyName == keyName;
  @override
  int get hashCode => Object.hash(problem, keyName);
  @override
  String toString() => switch (problem) {
        KeyFileProblem.malformed => 'GitCryptKeyFileException: not a git-crypt key file',
        KeyFileProblem.incompatible => 'GitCryptKeyFileException: made by a newer git-crypt',
        KeyFileProblem.namedKey => 'GitCryptKeyFileException: the named key "$keyName" (only the default key works)',
      };
}

final class GitCryptKey {
  /// Copies the bytes. [aesKey] must be 32 bytes and [hmacKey] 64.
  GitCryptKey(List<int> aesKey, List<int> hmacKey, {this.keyName})
      : aesKey = Uint8List.fromList(aesKey),
        hmacKey = Uint8List.fromList(hmacKey) {
    if (aesKey.length != aesKeyLength || hmacKey.length != hmacKeyLength) {
      throw ArgumentError('A git-crypt key is a 32-byte AES key and a 64-byte HMAC key');
    }
  }

  /// A fresh random key.
  factory GitCryptKey.generate() => GitCryptKey(randomBytes(aesKeyLength), randomBytes(hmacKeyLength));

  /// The key made from a recovery phrase's 256-bit seed (HKDF-SHA256, salt
  /// `noteduo-git-crypt-v1`, info `aes` / `hmac`). An ordinary git-crypt key: exported, desktop
  /// git-crypt unlocks with it.
  factory GitCryptKey.derivedFromSeed(List<int> seed) {
    final salt = utf8.encode('noteduo-git-crypt-v1');
    Uint8List derive(String info, int length) =>
        hkdfSha256(ikm: seed, salt: salt, info: utf8.encode(info), length: length);
    return GitCryptKey(derive('aes', aesKeyLength), derive('hmac', hmacKeyLength));
  }

  /// Reads a git-crypt key file. Throws a [GitCryptKeyFileException].
  factory GitCryptKey.fromKeyFile(List<int> data) {
    if (data.length == aesKeyLength + hmacKeyLength && !_startsWith(data, _magic)) {
      return GitCryptKey(data.sublist(0, aesKeyLength), data.sublist(aesKeyLength));
    }
    const malformed = GitCryptKeyFileException(KeyFileProblem.malformed);
    const incompatible = GitCryptKeyFileException(KeyFileProblem.incompatible);
    final r = _Reader(data);
    final magic = r.take(12);
    if (magic == null || !bytesEqual(magic, _magic)) throw malformed;
    final version = r.u32();
    if (version == null) throw malformed;
    if (version != _formatVersion) throw incompatible;
    String? name;
    while (true) {
      final id = r.u32();
      if (id == null) throw malformed;
      if (id == 0) break;
      final length = r.u32();
      if (length == null) throw malformed;
      if (id == 1) {
        final bytes = length <= 128 ? r.take(length) : null;
        if (bytes == null) throw malformed;
        name = utf8.decode(bytes, allowMalformed: true);
      } else if (id & 1 == 1) {
        throw incompatible;
      } else if (length > 1 << 20 || r.take(length) == null) {
        throw malformed;
      }
    }
    // Entries: keep the one with key version 0 (the only one git-crypt decrypts with).
    (List<int>, List<int>)? found;
    while (!r.isAtEnd) {
      var keyVersion = 0;
      List<int>? aes, hmac;
      while (true) {
        final id = r.u32();
        if (id == null) throw malformed;
        if (id == 0) break;
        final length = r.u32();
        if (length == null) throw malformed;
        switch (id) {
          case 1:
            final v = length == 4 ? r.u32() : null;
            if (v == null) throw malformed;
            keyVersion = v;
          case 3:
            aes = length == aesKeyLength ? r.take(length) : null;
            if (aes == null) throw malformed;
          case 5:
            hmac = length == hmacKeyLength ? r.take(length) : null;
            if (hmac == null) throw malformed;
          default:
            if (id & 1 == 1) throw incompatible;
            if (length > 1 << 20 || r.take(length) == null) throw malformed;
        }
      }
      if (keyVersion == 0 && aes != null && hmac != null) found = (aes, hmac);
    }
    if (found == null) throw malformed;
    if (name != null && name.isNotEmpty) {
      throw GitCryptKeyFileException(KeyFileProblem.namedKey, keyName: name);
    }
    return GitCryptKey(found.$1, found.$2);
  }

  static const aesKeyLength = 32;
  static const hmacKeyLength = 64;
  static const _formatVersion = 2;
  static const _magic = [0, 0x47, 0x49, 0x54, 0x43, 0x52, 0x59, 0x50, 0x54, 0x4B, 0x45, 0x59]; // \0GITCRYPTKEY

  final Uint8List aesKey;
  final Uint8List hmacKey;

  /// `git-crypt init -k <name>` keys. Note Duo only uses the default (unnamed) key.
  final String? keyName;

  /// Short stable id: the first 8 bytes of SHA-256 of the key material, hex. Used as the
  /// Keychain account and stored in vault settings; reveals nothing about the key.
  String get fingerprint => hexOf(sha256.convert([...aesKey, ...hmacKey]).bytes.sublist(0, 8));

  /// The key in git-crypt's key file format (byte-identical to `git-crypt export-key`).
  Uint8List get keyFile {
    final out = BytesBuilder()..add(_magic);
    void u32(int v) => out.add([v >> 24 & 0xFF, v >> 16 & 0xFF, v >> 8 & 0xFF, v & 0xFF]);
    u32(_formatVersion);
    final name = keyName;
    if (name != null && name.isNotEmpty) {
      final bytes = utf8.encode(name);
      u32(1);
      u32(bytes.length);
      out.add(bytes);
    }
    u32(0); // end of the header
    u32(1);
    u32(4);
    u32(0); // key version 0
    u32(3);
    u32(aesKeyLength);
    out.add(aesKey);
    u32(5);
    u32(hmacKeyLength);
    out.add(hmacKey);
    u32(0);
    return out.toBytes();
  }

  @override
  bool operator ==(Object other) =>
      other is GitCryptKey &&
      bytesEqual(other.aesKey, aesKey) &&
      bytesEqual(other.hmacKey, hmacKey) &&
      other.keyName == keyName;
  @override
  int get hashCode => Object.hash(fingerprint, keyName);

  /// Never prints the key itself.
  @override
  String toString() => 'GitCryptKey($fingerprint${keyName == null ? '' : ', $keyName'})';
}

bool _startsWith(List<int> data, List<int> prefix) =>
    data.length >= prefix.length && bytesEqual(data.sublist(0, prefix.length), prefix);

final class _Reader {
  _Reader(this.data);

  final List<int> data;
  int offset = 0;

  bool get isAtEnd => offset >= data.length;

  List<int>? take(int count) {
    if (count < 0 || data.length - offset < count) return null;
    final out = data.sublist(offset, offset + count);
    offset += count;
    return out;
  }

  int? u32() {
    final b = take(4);
    return b == null ? null : b[0] << 24 | b[1] << 16 | b[2] << 8 | b[3];
  }
}
