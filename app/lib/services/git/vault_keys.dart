import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:git_crypt/git_crypt.dart';

/// The device's vault keys (ENCRYPTION.md "The key"): the Keychain, synced with iCloud Keychain so
/// the user's other devices open the same vaults. Widget tests override it with a
/// [MemoryVaultKeyStore].
final vaultKeyStoreProvider = Provider<VaultKeyStore>((ref) => KeychainVaultKeyStore());

/// Keychain items, one per key, account = its fingerprint (as an earlier version of Note Duo
/// wrote them, so its keys still open their vaults): iCloud Keychain when the build and account
/// allow it, else this device only. Readable after the first unlock (sync runs while the phone
/// is locked).
///
/// A Mac build without iCloud Keychain (signed to run locally) keeps them in the login
/// keychain, which can't read all its items' data in one query (errSecParam): this device's
/// keys are then listed under [_index] and read one by one (internal 418).
final class KeychainVaultKeyStore implements VaultKeyStore {
  KeychainVaultKeyStore({FlutterSecureStorage? synced, FlutterSecureStorage? local})
    : _synced = synced ?? _storage(synchronizable: true),
      _local = local ?? _storage(synchronizable: false);

  static const _service = 'app.noteduo.vault-key';

  /// The item listing this device's keys (a JSON list of fingerprints); not a key record, so
  /// it is skipped where all items are read.
  static const _index = 'noteduo.fingerprints';

  static FlutterSecureStorage _storage({required bool synchronizable}) => FlutterSecureStorage(
    iOptions: IOSOptions(
      accountName: _service,
      accessibility: KeychainAccessibility.first_unlock,
      synchronizable: synchronizable,
    ),
    // On the Mac, iCloud Keychain items live in the data protection keychain; the
    // this-device fallback is the login keychain, as the git tokens.
    mOptions: MacOsOptions(
      accountName: _service,
      accessibility: KeychainAccessibility.first_unlock,
      synchronizable: synchronizable,
      usesDataProtectionKeychain: synchronizable,
    ),
  );

  final FlutterSecureStorage _synced, _local;

  @override
  Future<List<VaultKeyRecord>> all() async {
    final records = <String, VaultKeyRecord>{};
    for (final record in [...await _all(_local), ...await _all(_synced)]) {
      records[record.fingerprint] = record;
    }
    return records.values.toList();
  }

  Future<List<VaultKeyRecord>> _all(FlutterSecureStorage storage) async {
    try {
      return [for (final value in (await storage.readAll()).values) ?VaultKeyCodec.decode(value)];
    } on PlatformException {
      // No iCloud Keychain for this build; this device's login keychain: one by one.
      if (storage != _local) return const [];
    }
    return [for (final fingerprint in await _listed()) ?await _read(_local, fingerprint)];
  }

  @override
  Future<VaultKeyRecord?> byFingerprint(String fingerprint) async {
    if (await _read(_synced, fingerprint) case final record?) return record;
    final record = await _read(_local, fingerprint);
    // Saved before the list was kept: listed from now on.
    if (record != null) await _list(add: fingerprint);
    return record;
  }

  Future<VaultKeyRecord?> _read(FlutterSecureStorage storage, String fingerprint) async {
    try {
      final value = await storage.read(key: fingerprint);
      return value == null ? null : VaultKeyCodec.decode(value);
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> save(VaultKeyRecord record) async {
    final value = VaultKeyCodec.encode(record);
    // Written over the one before, and nothing is deleted: a delete takes the synced item and the
    // device's own together on iOS, and on Android, Windows and Linux they are one (internal 1942).
    try {
      await _synced.write(key: record.fingerprint, value: value);
    } on PlatformException {
      await _local.write(key: record.fingerprint, value: value);
      await _list(add: record.fingerprint);
    }
    // Files are encrypted with it next: it must be there.
    if (await byFingerprint(record.fingerprint) != record) throw const VaultKeyNotKept();
  }

  @override
  Future<void> remove(String fingerprint) async {
    for (final storage in [_synced, _local]) {
      try {
        await storage.delete(key: fingerprint);
      } on PlatformException {
        // Not there.
      }
    }
    await _list(remove: fingerprint);
  }

  /// The fingerprints listed under [_index].
  Future<List<String>> _listed() async {
    try {
      final value = await _local.read(key: _index);
      return value == null ? const [] : (jsonDecode(value) as List).cast<String>();
    } on Object {
      return const [];
    }
  }

  /// Adds or removes a fingerprint from the list. A failure leaves the key itself saved, and
  /// [byFingerprint] still finds it.
  Future<void> _list({String? add, String? remove}) async {
    final listed = await _listed();
    final next = {...listed.where((f) => f != remove), ?add}.toList();
    if (listEquals(next, listed)) return;
    try {
      await _local.write(key: _index, value: next.isEmpty ? null : jsonEncode(next));
    } on PlatformException {
      // See above.
    }
  }
}

/// A key written to the device's secure storage isn't there when read back.
final class VaultKeyNotKept implements Exception {
  const VaultKeyNotKept();
}

/// A key record as an earlier version of Note Duo keeps it in the Keychain (data as base64,
/// the date as seconds since 2001-01-01).
abstract final class VaultKeyCodec {
  static final _reference = DateTime.utc(2001);

  static String encode(VaultKeyRecord record) => jsonEncode({
    'origin': record.phrase == null ? 'keyFile' : 'recoveryPhrase',
    'keyFile': base64.encode(record.key.keyFile),
    if (record.phrase case final phrase?) 'seed': base64.encode(phrase.seed),
    'created': record.created.toUtc().difference(_reference).inMilliseconds / 1000,
    'fingerprint': record.fingerprint,
  });

  /// Null when [value] isn't a key record (an unknown item under the service).
  static VaultKeyRecord? decode(String value) {
    try {
      final json = jsonDecode(value) as Map<String, Object?>;
      final created = _reference.add(Duration(milliseconds: ((json['created'] as num) * 1000).round()));
      if (json['seed'] case final String seed when json['origin'] == 'recoveryPhrase') {
        return VaultKeyRecord.fromPhrase(RecoveryPhrase(base64.decode(seed)), created: created);
      }
      return VaultKeyRecord.fromKey(
        GitCryptKey.fromKeyFile(base64.decode(json['keyFile']! as String)),
        created: created,
      );
    } on Object {
      return null;
    }
  }
}
