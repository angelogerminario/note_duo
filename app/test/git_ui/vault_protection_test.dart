// Data Protection while the open vault is encrypted (ENCRYPTION.md "Locked iPhones and iPads"): on when encryption
// is turned on or an encrypted vault opens, back to the default when it's turned off, a
// plain vault untouched, and the Encryption page says when the folder refused it.
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:git_crypt/git_crypt.dart';
import 'package:note_duo/platform/file_protection.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/workspace_screen.dart';
import 'package:vault/vault.dart';

import '../bootstrap/locked_vault_test.dart' show encryptedVault;
import '../bootstrap/support.dart';
import 'fake_sync.dart';
import 'sync_pages_test.dart' show openSettings, tapKey;

Finder key(String k) => find.byKey(Key(k));

const unlessOpen = ('/memory/Alpha', ProtectionClass.completeUnlessOpen);
const byDefault = ('/memory/Alpha', ProtectionClass.completeUntilFirstUserAuthentication);

void main() {
  final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());

  LocalEncryption encryptionOf(WidgetTester tester) => ProviderScope.containerOf(
    tester.element(find.byType(WorkspaceScreen)),
  ).read(openVaultProvider).value!.encryption!;

  testWidgets('a plain vault is untouched; turned on: protected; turned off: the default again', (
    tester,
  ) async {
    final protection = FakeFileProtection();
    await pumpNoteDuo(
      tester,
      FakeVaultHost(),
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      protection: protection,
    );
    expect(protection.calls, isEmpty, reason: 'a plain vault is never touched');

    await encryptionOf(tester).turnOn(record);
    await tester.pumpAndSettle();
    expect(protection.calls, [unlessOpen]);

    await encryptionOf(tester).turnOff();
    await tester.pumpAndSettle();
    expect(protection.calls.where((c) => c.$1 == '/memory/Alpha'), [unlessOpen, byDefault]);
    expect(protection.calls.last, byDefault);
    await closeApp(tester);
  });

  testWidgets('a file that comes later is protected too', (tester) async {
    final host = FakeVaultHost()..files['a'] = await encryptedVault(record);
    await host.keys.save(record);
    final protection = FakeFileProtection();
    await pumpNoteDuo(
      tester,
      host,
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      protection: protection,
    );
    protection.calls.clear();
    await encryptionOf(tester).vault.writeText(VaultPath('New.md'), 'new');
    await tester.pumpAndSettle();
    expect(protection.calls, [('/memory/Alpha/New.md', ProtectionClass.completeUnlessOpen)]);
    await closeApp(tester);
  });

  testWidgets('an encrypted vault is protected as it opens; a refusal shows on the Encryption page', (
    tester,
  ) async {
    final host = FakeVaultHost()..files['a'] = await encryptedVault(record);
    await host.keys.save(record);
    final protection = FakeFileProtection(sticks: false);
    await pumpNoteDuo(
      tester,
      host,
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      protection: protection,
    );
    expect(protection.calls, [unlessOpen]);
    await openSettings(tester);
    await tapKey(tester, 'settings-encryption');
    expect(key('encryption-unprotected'), findsOneWidget);
    expect(find.textContaining('storage provider doesn’t let iOS lock its files'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a git vault encrypted in its repository is protected; turned off, back', (tester) async {
    final sync = FakeSync(state(encrypted: true));
    final protection = FakeFileProtection();
    await pumpNoteDuo(
      tester,
      FakeVaultHost(),
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      sync: sync,
      protection: protection,
    );
    expect(protection.calls, [unlessOpen]);
    sync.state = state();
    await tester.pumpAndSettle();
    expect(protection.calls, [unlessOpen, byDefault]);
    await openSettings(tester);
    await tapKey(tester, 'settings-encryption');
    expect(key('encryption-unprotected'), findsNothing);
    await closeApp(tester);
  });
}
