import 'dart:async';

import 'package:flutter/widgets.dart' show Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FButton, FDeterminateProgress;
import 'package:git_crypt/git_crypt.dart';
import 'package:note_duo/services/services.dart';
import 'package:sync/sync.dart';

import '../bootstrap/support.dart';
import 'fake_sync.dart';
import 'sync_pages_test.dart' show openSettings, tapKey;

// Encryption of a git vault: Settings › Current Vault › Encryption, the sync panel.

Future<void> pumpSync(WidgetTester tester, FakeSync sync, {FakeKeyFiles? keyFiles}) => pumpNoteDuo(
  tester,
  FakeVaultHost(),
  MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
  sync: sync,
  keyFiles: keyFiles,
);

Future<void> openEncryption(WidgetTester tester) async {
  await openSettings(tester);
  await tapKey(tester, 'settings-encryption');
}

/// The word the grid shows at [i] (0-based).
String gridWord(WidgetTester tester, int i) => tester.widget<Text>(key('phrase-word-$i')).data!;

void main() {
  testWidgets('turn on with a new key: the phrase, written down and checked, then the history choice', (
    tester,
  ) async {
    final sync = FakeSync(state());
    await pumpSync(tester, sync);
    await openSettings(tester);
    expect(
      find.descendant(of: key('settings-encryption'), matching: find.text('Off')),
      findsOneWidget,
      reason: 'the row says it',
    );
    await tapKey(tester, 'settings-encryption');
    expect(key('encryption-off'), findsOneWidget);
    await tapKey(tester, 'encryption-turn-on');
    expect(find.text('Keep your recovery phrase safe'), findsOneWidget);
    expect(
      find.textContaining('PDFs aren’t encrypted'),
      findsOneWidget,
      reason: 'what isn’t encrypted is said',
    );
    await tapKey(tester, 'encrypt-new-key');
    final words = [for (var i = 0; i < 24; i++) gridWord(tester, i)];
    await tapKey(tester, 'encrypt-written-down');

    expect(tester.widget<FButton>(key('encrypt-phrase-checked')).onPress, isNull);
    final asked = [
      for (var i = 0; i < 24; i++)
        if (key('phrase-check-$i').evaluate().isNotEmpty) i,
    ];
    expect(asked, hasLength(3));
    for (final i in asked) {
      await tester.enterText(key('phrase-check-$i'), ' ${words[i].toUpperCase()} ');
    }
    await tester.pump();
    await tapKey(tester, 'encrypt-phrase-checked');

    await tapKey(tester, 'encrypt-history-startFresh');
    sync.encryptGate = Completer();
    await tester.tap(key('encrypt-start'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Encrypting…'), findsOneWidget);
    sync.state = state(
      phase: SyncPhase.uploading,
      progress: const GitProgress(GitPhase.uploading, completed: 1000000, total: 4000000),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final bar = find.descendant(of: key('encrypt-git-work'), matching: find.byType(FDeterminateProgress));
    expect(tester.widget<FDeterminateProgress>(bar).value, 0.25, reason: 'every file goes up again');
    sync.encryptGate!.complete();
    await tester.pumpAndSettle();
    expect(sync.calls, ['encrypt startFresh']);
    expect(sync.key!.phrase!.words, words);
    expect(find.text('“Alpha” Is Encrypted'), findsOneWidget);
    await tapKey(tester, 'encrypt-done-close');
    expect(key('encryption-on'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('on: the key, its phrase shown in place, the key file exported, turned off', (tester) async {
    final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    final sync = FakeSync(state(encrypted: true))..key = record;
    final files = FakeKeyFiles();
    await pumpSync(tester, sync, keyFiles: files);
    await openEncryption(tester);
    expect(find.text(record.fingerprint), findsOneWidget);
    await tapKey(tester, 'encryption-show-phrase');
    expect(gridWord(tester, 0), record.phrase!.words.first);
    await tapKey(tester, 'encryption-hide-phrase');
    expect(key('phrase-grid'), findsNothing);

    await tapKey(tester, 'encryption-export');
    await tapKey(tester, 'encryption-export-cancel');
    expect(files.saved, isEmpty);
    await tapKey(tester, 'encryption-export');
    await tapKey(tester, 'encryption-export-confirm');
    expect(files.saved.single.$1, 'Alpha key');
    expect(files.saved.single.$2, record.key.keyFile);

    await tapKey(tester, 'encryption-turn-off');
    expect(find.textContaining('Uploads every file again without encryption'), findsOneWidget);
    await tapKey(tester, 'encryption-off-confirm');
    expect(sync.calls, ['decrypt']);
    expect(key('encryption-off'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('with the vault lock on, the phrase and the key file come after Face ID', (tester) async {
    final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    final files = FakeKeyFiles();
    final auth = FakeDeviceAuth();
    await pumpNoteDuo(
      tester,
      FakeVaultHost(),
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      sync: FakeSync(state(encrypted: true))..key = record,
      keyFiles: files,
      auth: auth,
      preferences: MemoryPreferencesStore({
        'vaultLock': {
          'a': {'isEnabled': true, 'requireAfter': 0},
        },
      }),
    );
    await openEncryption(tester);
    auth.succeeds = false;
    await tapKey(tester, 'encryption-show-phrase');
    expect(key('phrase-grid'), findsNothing);
    expect(find.text('Couldn’t confirm it’s you.'), findsOneWidget);
    await tapKey(tester, 'encryption-export');
    await tapKey(tester, 'encryption-export-confirm');
    expect(files.saved, isEmpty);

    auth.succeeds = true;
    await tapKey(tester, 'encryption-show-phrase');
    expect(gridWord(tester, 0), record.phrase!.words.first);
    await closeApp(tester);
  });

  testWidgets('locked: the panel leads to Unlock; a wrong key is said, the right key file opens it', (
    tester,
  ) async {
    final right = GitCryptKey.generate();
    final sync = FakeSync(state(problem: const SyncEncryptionLocked(), encrypted: true))
      ..opensWith.add(right.fingerprint);
    await pumpSync(tester, sync, keyFiles: FakeKeyFiles(right.keyFile));
    await tapKey(tester, 'git-attention');
    await tapKey(tester, 'sync-unlock');
    expect(key('unlock-vault'), findsOneWidget);

    // One ending in a short word, which shows the word suggestions and grows the sheet (the
    // Unlock button moves down while it does).
    var wrong = RecoveryPhrase.generate();
    while (wrong.words.last.length >= 4) {
      wrong = RecoveryPhrase.generate();
    }
    final other = wrong.words.join(' ');
    await tester.enterText(key('phrase-input'), other);
    await tester.pump();
    expect(key('phrase-status'), findsNothing, reason: 'a whole phrase needs no words');
    await tapKey(tester, 'key-submit');
    expect(find.text('This key doesn’t open this vault.'), findsOneWidget);

    await tester.tap(find.descendant(of: key('key-source'), matching: find.text('Key File')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'key-file-choose');
    expect(sync.calls, ['unlock']);
    expect(key('sync-panel'), findsOneWidget, reason: 'back to the overview');
    expect(key('sync-problem'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the phrase field counts, names unknown words and completes the last one', (tester) async {
    await pumpSync(tester, FakeSync(state(problem: const SyncEncryptionLocked(), encrypted: true)));
    await openEncryption(tester);
    await tapKey(tester, 'encryption-unlock');
    await tester.enterText(key('phrase-input'), 'abandon ability');
    await tester.pump();
    expect(find.text('2 of 24 words.'), findsOneWidget);
    await tester.enterText(
      key('phrase-input'),
      ['abandon', 'zzzz', for (var i = 0; i < 22; i++) 'able'].join(' '),
    );
    await tester.pump();
    expect(find.text('Not in the word list: word 2.'), findsOneWidget);
    await tester.enterText(key('phrase-input'), 'abandon ab');
    await tester.pump();
    expect(key('phrase-suggestion-able'), findsOneWidget);
    await tapKey(tester, 'phrase-suggestion-ability');
    expect(find.text('2 of 24 words.'), findsOneWidget);
    await closeApp(tester);
  });
}
