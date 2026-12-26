import 'dart:convert';
import 'dart:typed_data';

import 'package:git_crypt/git_crypt.dart';
import 'package:test/test.dart';

void main() {
  Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));

  test('records come from a phrase or a key file', () {
    final phrase = RecoveryPhrase.generate();
    final fromPhrase = VaultKeyRecord.fromPhrase(phrase);
    expect(fromPhrase.key, phrase.key);
    expect(fromPhrase.fingerprint, phrase.key.fingerprint);
    final key = GitCryptKey.generate();
    final fromKey = VaultKeyRecord.fromKey(key);
    expect(fromKey.phrase, isNull);
    expect(fromKey.toString(), isNot(contains(hexOf(key))));
    // The same key typed again is the same record.
    expect(VaultKeyRecord.fromPhrase(RecoveryPhrase.parse(phrase.words.join(' '))), fromPhrase);
  });

  test('lookup by fingerprint and by an encrypted sample', () async {
    final a = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    final b = VaultKeyRecord.fromKey(GitCryptKey.generate());
    final store = MemoryVaultKeyStore([a]);
    await store.save(b);
    expect(await store.byFingerprint(b.fingerprint), b);
    expect(await store.byFingerprint('0000000000000000'), isNull);

    final sample = GitCrypt.encrypt(bytes('note'), b.key);
    // Plain samples (an unencrypted .gitignore) are passed over.
    expect(await store.decrypting([bytes('plain'), sample]), b);
    expect(await store.decrypting([bytes('plain')]), isNull);
    expect(await store.decrypting([GitCrypt.encrypt(bytes('x'), GitCryptKey.generate())]), isNull);

    await store.remove(b.fingerprint);
    expect(await store.decrypting([sample]), isNull);
    expect(await store.all(), [a]);
  });
}

String hexOf(GitCryptKey key) => key.keyFile.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
