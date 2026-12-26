import 'dart:typed_data';

import 'cipher.dart';
import 'key.dart';
import 'recovery_phrase.dart';

// The vault keys a device keeps. Where they are stored (Keychain, iCloud Keychain) is app code: it
// implements [VaultKeyStore].

/// A vault key and where it came from.
final class VaultKeyRecord {
  /// A key made from a 24-word recovery phrase (the phrase can be shown again).
  VaultKeyRecord.fromPhrase(RecoveryPhrase this.phrase, {DateTime? created})
    : key = phrase.key,
      created = created ?? DateTime.now();

  /// A key imported from a git-crypt key file: the file is its only backup.
  VaultKeyRecord.fromKey(this.key, {DateTime? created}) : phrase = null, created = created ?? DateTime.now();

  final GitCryptKey key;

  /// Null for a key from a key file.
  final RecoveryPhrase? phrase;
  final DateTime created;

  String get fingerprint => key.fingerprint;

  @override
  bool operator ==(Object other) => other is VaultKeyRecord && other.key == key;
  @override
  int get hashCode => key.hashCode;
  @override
  String toString() => 'VaultKeyRecord($fingerprint${phrase == null ? ', key file' : ''})';
}

/// The device's vault keys.
abstract interface class VaultKeyStore {
  Future<List<VaultKeyRecord>> all();

  /// The key with [fingerprint], if kept (a store may find one by name that [all] can't
  /// list: the Mac's login keychain).
  Future<VaultKeyRecord?> byFingerprint(String fingerprint);

  /// Saves [record], replacing one with the same fingerprint.
  Future<void> save(VaultKeyRecord record);
  Future<void> remove(String fingerprint);
}

extension VaultKeyLookup on VaultKeyStore {
  /// The stored key that decrypts the first encrypted one of [samples] (blobs as stored).
  Future<VaultKeyRecord?> decrypting(List<Uint8List> samples) async {
    final sample = samples.where(GitCrypt.isEncrypted).firstOrNull;
    if (sample == null) return null;
    for (final record in await all()) {
      if (GitCrypt.canDecrypt(sample, record.key)) return record;
    }
    return null;
  }
}

/// Keys in memory (tests, previews).
final class MemoryVaultKeyStore implements VaultKeyStore {
  MemoryVaultKeyStore([Iterable<VaultKeyRecord> records = const []]) {
    records.forEach(_save);
  }

  final _records = <String, VaultKeyRecord>{};

  @override
  Future<List<VaultKeyRecord>> all() async => [..._records.values];

  @override
  Future<VaultKeyRecord?> byFingerprint(String fingerprint) async => _records[fingerprint];

  @override
  Future<void> save(VaultKeyRecord record) async => _save(record);

  void _save(VaultKeyRecord record) => _records[record.fingerprint] = record;

  @override
  Future<void> remove(String fingerprint) async => _records.remove(fingerprint);
}
