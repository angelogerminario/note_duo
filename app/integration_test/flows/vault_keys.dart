// Vault keys in the device's real secure storage: a test's fakes can't show what it does (internal 1942).
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_crypt/git_crypt.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/services/git/vault_keys.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets("files are encrypted with the system's AES, off the UI isolate too", (tester) async {
    // Not used unless it gives the same bytes as Dart's.
    expect(GitCrypt.usesSystemAes, isTrue);
    expect(await tester.runAsync(() => Isolate.run(() => GitCrypt.usesSystemAes)), isTrue);
  });

  testWidgets('a saved key is there for the next launch, saved twice too, and goes when removed', (
    tester,
  ) async {
    final phrase = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    final file = VaultKeyRecord.fromKey(GitCryptKey.generate());
    addTearDown(() async {
      for (final record in [phrase, file]) {
        await KeychainVaultKeyStore().remove(record.fingerprint);
      }
    });
    for (final record in [phrase, file, phrase]) {
      await KeychainVaultKeyStore().save(record);
    }
    final next = KeychainVaultKeyStore();
    expect(await next.byFingerprint(phrase.fingerprint), phrase);
    expect(await next.byFingerprint(file.fingerprint), file);
    expect(await next.all(), containsAll([phrase, file]));

    await next.remove(phrase.fingerprint);
    expect(await KeychainVaultKeyStore().byFingerprint(phrase.fingerprint), isNull);
    expect(await KeychainVaultKeyStore().byFingerprint(file.fingerprint), file);
  });
}
