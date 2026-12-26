// The vault's picture: the app's cat, whose eyes say how the sync is, and its menu in
// words; the pattern of its name stays a choice. Mock files in memory.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/git_ui/vault_mood.dart';
import 'package:note_duo/services/services.dart';
import 'package:sync/sync.dart';

import '../shell/support.dart';

const _settings = GitVaultSettings(
  remoteUrl: 'https://example.com/a/b.git',
  branch: 'main',
  authorName: 'A',
  authorEmail: 'a@example.com',
  deviceName: 'Mac',
);

Finder _key(String key) => find.byKey(Key(key));

void main() {
  test('what needs the user first, then the work, then the connection', () {
    VaultMood mood({SyncPhase phase = SyncPhase.idle, SyncProblem? problem}) =>
        VaultMood.of(SyncState(settings: _settings, phase: phase, problem: problem));
    expect(mood(), VaultMood.saved);
    expect(mood(problem: const SyncReadOnly()), VaultMood.saved);
    expect(mood(phase: SyncPhase.uploading), VaultMood.syncing);
    expect(mood(problem: const SyncOffline()), VaultMood.offline);
    expect(mood(problem: const SyncAuthFailed()), VaultMood.needsYou);
    expect(mood(phase: SyncPhase.checking, problem: const SyncAuthFailed()), VaultMood.needsYou);
    expect({for (final m in VaultMood.values) m.cat}, hasLength(4));
  });

  testWidgets('the eyes, the vault list’s words and the screen reader’s say the same', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpNoteDuo(
      tester,
      await hostWith({'A.md': 'x'}),
      alphaOpen(),
      size: const Size(1200, 800),
      overrides: [vaultMoodProvider.overrideWithValue(VaultMood.offline)],
    );
    final cat = find.descendant(of: _key('vault-picture'), matching: find.byType(Cat));
    expect(tester.widget<Cat>(cat).eyes, CatEyes.shut);
    expect(find.bySemanticsLabel(RegExp('No connection.*Alpha', dotAll: true)), findsOneWidget);
    await tester.tap(_key('open-vaults'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No connection'), findsOneWidget);
    semantics.dispose();
    await closeApp(tester);
  });

  testWidgets('the vault’s settings: its pattern instead of the cat, kept on this device', (tester) async {
    final preferences = MemoryPreferencesStore();
    await pumpNoteDuo(
      tester,
      await hostWith({'A.md': 'x'}),
      alphaOpen(),
      size: const Size(1200, 900),
      preferences: preferences,
    );
    expect(find.descendant(of: _key('sidebar'), matching: find.byType(VaultIdenticon)), findsNothing);
    await tester.tap(_key('open-settings'));
    await tester.pumpAndSettle();
    await tester.tap(_key('vault-face'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pattern'));
    await tester.pumpAndSettle();
    expect(preferences.saved!['vault.patterns'], ['a']);
    expect(
      find.descendant(of: _key('settings-vault'), matching: find.byType(VaultIdenticon)),
      findsOneWidget,
    );
    await closeApp(tester);
  });
}
