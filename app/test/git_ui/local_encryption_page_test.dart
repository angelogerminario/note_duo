// Settings › Encryption for a local vault: no history step, every file encrypted in the
// folder, progress, files other apps added, a read-only folder.
import 'dart:convert';

import 'package:flutter/widgets.dart' show Key, Text;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:git_crypt/git_crypt.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart';

import '../bootstrap/support.dart';
import 'sync_pages_test.dart' show openSettings, tapKey;

Finder key(String k) => find.byKey(Key(k));

String gridWord(WidgetTester tester, int i) => tester.widget<Text>(key('phrase-word-$i')).data!;

LocalEncryption encryptionOf(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(key('encryption-page')),
).read(openVaultProvider).value!.encryption!;

Future<MemoryFileSystem> vaultWithNote() async {
  final fs = MemoryFileSystem();
  await fs.write('Note.md', utf8.encode('# Note\n'));
  return fs;
}

void main() {
  testWidgets('turned on with a new key, no history step: the files are encrypted; turned off', (
    tester,
  ) async {
    final host = FakeVaultHost();
    final fs = host.files['a'] = await vaultWithNote();
    await pumpNoteDuo(tester, host, MemoryVaultRegistryStore(const VaultList([vaultA], 'a')));
    await openSettings(tester);
    expect(
      find.descendant(of: key('settings-encryption'), matching: find.text('Off')),
      findsOneWidget,
      reason: 'the row says it',
    );
    await tapKey(tester, 'settings-encryption');
    expect(key('encryption-off'), findsOneWidget);
    expect(find.text('Files in the folder aren’t encrypted.'), findsOneWidget);

    await tapKey(tester, 'encryption-turn-on');
    expect(find.text('Keep your recovery phrase safe'), findsOneWidget);
    expect(find.textContaining('any other app'), findsOneWidget, reason: 'the folder’s files');
    expect(find.textContaining('repository'), findsNothing);
    await tapKey(tester, 'encrypt-new-key');
    final words = [for (var i = 0; i < 24; i++) gridWord(tester, i)];
    await tapKey(tester, 'encrypt-written-down');
    for (var i = 0; i < 24; i++) {
      if (key('phrase-check-$i').evaluate().isNotEmpty) {
        await tester.enterText(key('phrase-check-$i'), words[i]);
      }
    }
    await tester.pump();
    expect(find.text('Encrypt Vault'), findsOneWidget);
    await tapKey(tester, 'encrypt-phrase-checked');
    expect(key('encrypt-history-keepHistory'), findsNothing);
    expect(find.text('“Alpha” Is Encrypted'), findsOneWidget);
    expect(GitCrypt.isEncrypted(await fs.read('Note.md')), isTrue);
    expect((await host.keys.all()).single.phrase!.words, words);

    await tapKey(tester, 'encrypt-done-close');
    expect(key('encryption-on'), findsOneWidget);
    expect(find.text('Every file is encrypted in the folder. Names stay readable.'), findsOneWidget);
    expect(find.textContaining('git-crypt unlock'), findsNothing, reason: 'no Mac line for a local vault');

    await tapKey(tester, 'encryption-turn-off');
    expect(find.text('Rewrites every file without encryption so other apps can open them.'), findsOneWidget);
    await tapKey(tester, 'encryption-off-confirm');
    expect(key('encryption-off'), findsOneWidget);
    expect(utf8.decode(await fs.read('Note.md')), '# Note\n');
    await closeApp(tester);
  });

  testWidgets('progress while converting; files other apps added, encrypted now', (tester) async {
    final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    final host = FakeVaultHost();
    final fs = host.files['a'] = await vaultWithNote();
    await pumpNoteDuo(tester, host, MemoryVaultRegistryStore(const VaultList([vaultA], 'a')));
    await openSettings(tester);
    await tapKey(tester, 'settings-encryption');
    final encryption = encryptionOf(tester);
    await encryption.turnOn(record);
    await tester.pumpAndSettle();
    expect(key('encryption-on'), findsOneWidget);

    encryption.state.value = const LocalEncryptionState(LocalEncryptionPhase.decrypting, done: 3, total: 10);
    await tester.pumpAndSettle();
    expect(key('encryption-converting'), findsOneWidget);
    expect(find.text('Decrypting… 3 of 10 files'), findsOneWidget);
    expect(key('encryption-turn-off'), findsNothing);

    await fs.write('Dropped.md', utf8.encode('dropped\n'));
    encryption.state.value = LocalEncryptionState(
      LocalEncryptionPhase.on,
      unencrypted: [VaultPath('Dropped.md')],
    );
    await tester.pumpAndSettle();
    expect(find.text('1 file not encrypted'), findsOneWidget);
    await tapKey(tester, 'encryption-encrypt-now');
    expect(GitCrypt.isEncrypted(await fs.read('Dropped.md')), isTrue);
    expect(key('encryption-unencrypted'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a picked folder encrypted elsewhere: its state and key, nothing to change', (tester) async {
    final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    const folder = VaultRecord(id: 'f', kind: VaultKind.folder, name: 'Picked', bookmark: 'b', path: '/p');
    final host = FakeVaultHost();
    await host.keys.save(record);
    final fs = host.files['f'] = MemoryFileSystem();
    await fs.write('Note.md', GitCrypt.encrypt(utf8.encode('note\n'), record.key));
    await fs.createFolder('.noteduo');
    final marker = VaultEncryptionMarker(keyFingerprint: record.fingerprint);
    await fs.write(VaultEncryptionMarker.path.value, utf8.encode(jsonEncode(marker.toJson())));
    await pumpNoteDuo(tester, host, MemoryVaultRegistryStore(const VaultList([folder], 'f')));
    await openSettings(tester);
    await tapKey(tester, 'settings-encryption');
    expect(key('encryption-on'), findsOneWidget);
    expect(
      find.text('Other apps use this folder’s files too, so encryption can’t be turned on or off here.'),
      findsOneWidget,
    );
    expect(find.text(record.fingerprint), findsOneWidget);
    expect(key('encryption-turn-off'), findsNothing);
    await closeApp(tester);
  });
}
