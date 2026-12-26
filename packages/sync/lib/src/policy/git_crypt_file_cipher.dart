// The cipher of an encrypted local vault (ENCRYPTION.md "Local vaults"): each file in git-crypt's blob
// format, the same key as a git vault's. Here because it joins `vault` and `git_crypt`.
import 'dart:typed_data';

import 'package:git_crypt/git_crypt.dart';
import 'package:vault/vault.dart';

final class GitCryptFileCipher implements VaultFileCipher {
  /// [encryptsWrites] false while turning encryption off: reads decrypt, writes stay plain.
  const GitCryptFileCipher(this.key, {this.encryptsWrites = true});

  final GitCryptKey key;
  final bool encryptsWrites;

  @override
  Uint8List encrypt(Uint8List data) => encryptsWrites ? GitCrypt.encrypt(data, key) : data;

  @override
  Uint8List decrypt(Uint8List data) => GitCrypt.decrypt(data, key);

  @override
  bool isEncrypted(Uint8List header) => GitCrypt.isEncrypted(header);

  @override
  int get headerLength => GitCrypt.overhead;
}
