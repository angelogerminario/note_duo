// An encrypted local vault whose key isn't on this device: the gate asks for the key, opens
// the vault with it, and switching to it closes the open vault.
import 'dart:convert';

import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:git_crypt/git_crypt.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart';

import 'support.dart';

Finder key(String k) => find.byKey(Key(k));

/// Alpha's files encrypted with [record]'s key.
Future<MemoryFileSystem> encryptedVault(VaultKeyRecord record) async {
  final fs = MemoryFileSystem();
  await fs.write('Note.md', GitCrypt.encrypt(utf8.encode('# Secret\n'), record.key));
  await fs.createFolder('.noteduo');
  final marker = VaultEncryptionMarker(keyFingerprint: record.fingerprint);
  await fs.write(VaultEncryptionMarker.path.value, utf8.encode(jsonEncode(marker.toJson())));
  return fs;
}

void main() {
  final phrase = RecoveryPhrase.generate();
  final record = VaultKeyRecord.fromPhrase(phrase);

  Future<void> enterPhrase(WidgetTester tester, RecoveryPhrase words) async {
    await tester.enterText(key('phrase-input'), words.words.join(' '));
    await tester.pump();
    await tester.ensureVisible(key('key-submit'));
    await tester.pumpAndSettle();
    await tester.tap(key('key-submit'));
    await tester.pumpAndSettle();
  }

  testWidgets('a locked vault asks for its key: a wrong one is refused, the right one opens it', (
    tester,
  ) async {
    final host = FakeVaultHost()..files['a'] = await encryptedVault(record);
    final store = MemoryVaultRegistryStore(const VaultList([vaultA, vaultB], 'a'));
    await pumpNoteDuo(tester, host, store);
    expect(key('vault-locked'), findsOneWidget);
    expect(find.text('“Alpha” is encrypted'), findsOneWidget);
    expect(find.text('Beta'), findsWidgets, reason: 'the other vaults are offered');

    await enterPhrase(tester, RecoveryPhrase.generate());
    expect(find.text('This key doesn’t open this vault.'), findsOneWidget);
    expect(await host.keys.all(), isEmpty);

    await enterPhrase(tester, phrase);
    expect(key('vault-status'), findsOneWidget);
    expect((await host.keys.all()).single.fingerprint, record.fingerprint);
    await closeApp(tester);
  });

  for (final keep in [true, false]) {
    testWidgets('encryption changed outside: ${keep ? 'kept' : 'opened without it'}', (tester) async {
      final host = FakeVaultHost()..files['a'] = await encryptedVault(record);
      await host.keys.save(record);
      await host.known.set('a', record.fingerprint);
      final mark = VaultEncryptionMarker.path.value;
      await host.files['a']!.delete(mark);
      await pumpNoteDuo(tester, host, MemoryVaultRegistryStore(const VaultList([vaultA, vaultB], 'a')));
      expect(find.text('Encryption of “Alpha” was turned off'), findsOneWidget);
      expect(find.text('Beta'), findsWidgets, reason: 'the other vaults are offered');

      await tester.tap(key(keep ? 'encryption-changed-keep' : 'encryption-changed-accept'));
      await tester.pumpAndSettle();
      expect(key('vault-status'), findsOneWidget);
      final now = await Vault.encryptionMarker(host.files['a']!);
      expect(now?.isTurningOff, !keep);
      expect(await host.known.of('a'), keep ? record.fingerprint : null);
      await closeApp(tester);
    });
  }

  testWidgets('switching to a locked vault closes the open one and asks for the key', (tester) async {
    final host = FakeVaultHost()..files['a'] = await encryptedVault(record);
    final store = MemoryVaultRegistryStore(const VaultList([vaultA, vaultB], 'b'));
    await pumpNoteDuo(tester, host, store);
    expect(key('vault-status'), findsOneWidget);
    final container = ProviderScope.containerOf(tester.element(key('vault-status')));
    await container.read(openVaultProvider.notifier).open(vaultA);
    await tester.pumpAndSettle();
    expect(key('vault-locked'), findsOneWidget);
    expect(store.list.currentId, 'a');

    // Once the key is on this device (iCloud Keychain synced it), Try Again opens it.
    await host.keys.save(record);
    await tester.ensureVisible(key('vault-locked-retry'));
    await tester.pumpAndSettle();
    await tester.tap(key('vault-locked-retry'));
    await tester.pumpAndSettle();
    expect(key('vault-status'), findsOneWidget);
    await closeApp(tester);
  });
}
