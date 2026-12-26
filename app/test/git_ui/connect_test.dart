import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';

import '../bootstrap/support.dart';
import 'fake_sync.dart';
import 'sync_pages_test.dart' show openSettings, tapKey;

// Settings › Connect to Git, the setup in connect mode, and Sync › Options › Stop Syncing.

const picked = VaultRecord(id: 'p', kind: VaultKind.folder, name: 'Picked', bookmark: 'bm:/Picked');
const gitVault = VaultRecord(id: 'g', kind: VaultKind.git, name: 'Notes', folderName: 'Notes');

/// Taps [k], whose action reopens the vault: the closing session finishes in real time (the
/// indexer's stream subscriptions), which fake time never flushes.
Future<void> tapReopening(WidgetTester tester, String k) async {
  await tester.ensureVisible(key(k));
  await tester.tap(key(k));
  for (var i = 0; i < 5; i++) {
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  }
  await tester.pumpAndSettle();
}

/// Settings › Connect to Git…, another server, an address, Continue (it reopens the vault).
Future<void> connect(WidgetTester tester) async {
  await tapKey(tester, 'settings-connect-git');
  expect(key('git-setup'), findsOneWidget);
  expect(key('panel-back'), findsNothing, reason: 'Settings has its own back');
  await tapKey(tester, 'git-setup-server');
  await tester.enterText(key('git-address'), 'https://github.com/octo/notes');
  await tester.pump();
  await tapReopening(tester, 'git-setup-continue');
}

void main() {
  testWidgets('a built-in vault connects in place and reopens as a git vault', (tester) async {
    final host = FakeVaultHost();
    final store = MemoryVaultRegistryStore(const VaultList([vaultA], 'a'));
    await pumpNoteDuo(tester, host, store);
    await openSettings(tester);
    await connect(tester);
    expect(host.connects.single.$1, 'a');
    expect(host.connects.single.$2.url, 'https://github.com/octo/notes');
    expect(store.list.vaults.single.kind, VaultKind.git);
    expect(store.list.vaults.single.id, 'a');
    expect(find.text('Your vault is ready'), findsOneWidget, reason: 'the setup stays to its end');
    await tapKey(tester, 'git-setup-finish');
    expect(key('settings-root'), findsOneWidget, reason: 'back to Settings');
    await closeApp(tester);
  });

  testWidgets('a picked folder: a copy is connected and opened; the folder stays on the list', (
    tester,
  ) async {
    final host = FakeVaultHost();
    final store = MemoryVaultRegistryStore(const VaultList([picked], 'p'));
    await pumpNoteDuo(tester, host, store);
    await openSettings(tester);
    await tapKey(tester, 'settings-connect-git');
    expect(find.text('A copy is connected'), findsOneWidget, reason: 'said on the first step');
    await tapKey(tester, 'settings-back');
    await connect(tester);
    expect(
      [for (final v in store.list.vaults) (v.id, v.kind)],
      [('p', VaultKind.folder), ('git1', VaultKind.git)],
    );
    expect(store.list.currentId, 'git1');
    await closeApp(tester);
  });

  testWidgets('Stop Syncing, confirmed in place: the vault reopens as a built-in one', (tester) async {
    final host = FakeVaultHost();
    final store = MemoryVaultRegistryStore(const VaultList([gitVault], 'g'));
    await pumpNoteDuo(tester, host, store, sync: FakeSync(state()));
    await openSettings(tester);
    await tapKey(tester, 'settings-git');
    expect(key('sync-panel'), findsOneWidget, reason: 'Settings’ Git Sync is the Sync panel');
    await tapKey(tester, 'sync-options');
    await tapKey(tester, 'git-disconnect');
    expect(find.text('Stop syncing this vault?'), findsOneWidget);
    await tapKey(tester, 'git-disconnect-cancel');
    expect(host.disconnects, isEmpty);
    await tapKey(tester, 'git-disconnect');
    await tapReopening(tester, 'git-disconnect-confirm');
    expect(host.disconnects, ['g']);
    expect(store.list.vaults.single.kind, VaultKind.builtIn);
    expect(key('settings-root'), findsOneWidget, reason: 'back to Settings');
    await closeApp(tester);
  });
}
