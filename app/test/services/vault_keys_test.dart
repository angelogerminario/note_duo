import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:git_crypt/git_crypt.dart';
import 'package:note_duo/services/git/vault_keys.dart';

// Vault key records as the Keychain keeps them (the form an earlier version of Note Duo
// wrote), and the store on a Mac build without the data protection keychain (internal 418).

/// The Mac's login keychain: items one by one, but no query for all of them with their data
/// (errSecParam, -50: what a file-based keychain answers).
final class _LoginKeychain extends Fake implements FlutterSecureStorage {
  final items = <String, String>{};
  bool full = false, forgets = false;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => items[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (full) throw PlatformException(code: 'full');
    if (forgets) return;
    value == null ? items.remove(key) : items[key] = value;
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => items.remove(key);

  @override
  Future<Map<String, String>> readAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => throw PlatformException(code: 'Unexpected security result code', details: -50);
}

/// iCloud Keychain in a build not entitled to it: every call fails.
final class _NoSyncedKeychain extends Fake implements FlutterSecureStorage {
  static Never _fail() => throw PlatformException(code: 'Unexpected security result code', details: -34018);

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _fail();

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _fail();

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _fail();

  @override
  Future<Map<String, String>> readAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => _fail();
}

void main() {
  test('a phrase record keeps its phrase; a key file record its key', () {
    final created = DateTime.utc(2026, 11, 24, 8, 30);
    final phrase = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate(), created: created);
    final back = VaultKeyCodec.decode(VaultKeyCodec.encode(phrase))!;
    expect(back, phrase);
    expect(back.phrase!.words, phrase.phrase!.words);
    expect(back.created, created);

    final file = VaultKeyRecord.fromKey(GitCryptKey.generate(), created: created);
    final fileBack = VaultKeyCodec.decode(VaultKeyCodec.encode(file))!;
    expect((fileBack, fileBack.phrase), (file, null));
  });

  test("an earlier version's encoding: base64 data, seconds since 2001, the fingerprint", () {
    final record = VaultKeyRecord.fromPhrase(
      RecoveryPhrase.generate(),
      created: DateTime.utc(2001, 1, 1, 0, 1),
    );
    final json = jsonDecode(VaultKeyCodec.encode(record)) as Map<String, Object?>;
    expect(json['origin'], 'recoveryPhrase');
    expect(json['created'], 60);
    expect(json['fingerprint'], record.fingerprint);
    expect(base64.decode(json['keyFile']! as String), record.key.keyFile);
  });

  test('anything else under the service is skipped', () {
    expect(VaultKeyCodec.decode('not json'), isNull);
    expect(VaultKeyCodec.decode('{"origin":"keyFile","keyFile":"AAAA","created":0}'), isNull);
  });

  test('one storage for both kinds, as on Android: a saved key stays', () async {
    final storage = _LoginKeychain();
    final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    await KeychainVaultKeyStore(synced: storage, local: storage).save(record);
    expect(await KeychainVaultKeyStore(synced: storage, local: storage).byFingerprint(record.fingerprint), record);
  });

  test('a key the storage doesn’t keep is an error', () async {
    final storage = _LoginKeychain()..forgets = true;
    final store = KeychainVaultKeyStore(synced: storage, local: storage);
    await expectLater(
      store.save(VaultKeyRecord.fromPhrase(RecoveryPhrase.generate())),
      throwsA(isA<VaultKeyNotKept>()),
    );
  });

  group('a Mac build on the login keychain', () {
    // A key saved on such a Mac was "missing" at the next launch: it went to the login
    // keychain, whose items can't all be read at once.
    test('a saved key is there at the next launch', () async {
      final login = _LoginKeychain();
      final phrase = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
      final file = VaultKeyRecord.fromKey(GitCryptKey.generate());
      final first = KeychainVaultKeyStore(synced: _NoSyncedKeychain(), local: login);
      await first.save(phrase);
      await first.save(file);

      final next = KeychainVaultKeyStore(synced: _NoSyncedKeychain(), local: login);
      expect(await next.all(), unorderedEquals([phrase, file]));
      expect(await next.byFingerprint(phrase.fingerprint), phrase);
      final sample = GitCrypt.encrypt(Uint8List.fromList(utf8.encode('note')), file.key);
      expect(await next.decrypting([sample]), file);

      await next.remove(phrase.fingerprint);
      expect(await next.all(), [file]);
      expect(await next.byFingerprint(phrase.fingerprint), isNull);
    });

    test('a key that can’t be written leaves the one before', () async {
      final login = _LoginKeychain();
      final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
      final store = KeychainVaultKeyStore(synced: _NoSyncedKeychain(), local: login);
      await store.save(record);
      login.full = true;
      await expectLater(store.save(record), throwsA(isA<PlatformException>()));
      expect(await store.byFingerprint(record.fingerprint), record);
    });

    test('a key saved before the list of keys is found by its fingerprint, then listed', () async {
      final login = _LoginKeychain();
      final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
      login.items[record.fingerprint] = VaultKeyCodec.encode(record);
      final store = KeychainVaultKeyStore(synced: _NoSyncedKeychain(), local: login);
      expect(await store.all(), isEmpty, reason: 'nothing says it is there');
      expect(await store.byFingerprint(record.fingerprint), record);
      expect(await store.all(), [record]);
    });
  });
}
