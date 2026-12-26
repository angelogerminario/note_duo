// The workspace through the app's providers, on temporary folders: tabs kept per vault on
// the device (never in the vault), restored at the next launch and after a switch, and
// following files moved in the vault.
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../services/support.dart';

void main() {
  late AppDirectories dirs;

  setUp(() async => dirs = await tempDirectories());

  Future<ProviderContainer> launch() async {
    final c = appContainer(dirs, FakeFolderAccess());
    addTearDown(c.dispose);
    c.listen(workspaceProvider, (_, _) {});
    await c.read(openVaultProvider.future);
    await c.read(workspaceProvider.future);
    return c;
  }

  Future<Workspace> workspace(ProviderContainer c) => c.read(workspaceProvider.future);
  WorkspaceNotifier tabs(ProviderContainer c) => c.read(workspaceProvider.notifier);
  Future<VaultSession> session(ProviderContainer c) async {
    final open = await c.read(openVaultProvider.future);
    return open!;
  }

  List<Destination> currents(Workspace ws) => [for (final t in ws.tabs) t.destination];

  final a = NoteDestination(VaultPath('a.md'));
  final b = NoteDestination(VaultPath('b.md'));

  test('the tabs come back at the next launch, stored on the device only', () async {
    final first = await launch();
    await first.read(openVaultProvider.notifier).createBuiltIn('One');
    final vault = await session(first);
    expect(currents(await workspace(first)), [Destination.home]);
    tabs(first)
      ..open(a)
      ..open(b, newTab: true);
    final page = (await workspace(first)).activeTab.current.id;
    tabs(first).setView(page, const EditorViewState(scrollOffset: 240));
    first.dispose(); // writes what is waiting

    final saved = File('${dirs.support}/workspaces/${vault.record.id}.json');
    // The write runs after dispose: wait for it (a fixed delay flaked under a full run's load).
    for (var i = 0; i < 40 && !saved.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(saved.existsSync(), isTrue);
    final inVault = await filesUnder(vault.root);
    expect(inVault.where((f) => f.contains('workspace')), isEmpty);

    final second = await launch();
    final restored = await workspace(second);
    expect(currents(restored), [a, b]);
    expect(restored.current, b);
    expect(restored.activeTab.current.view.scrollOffset, 240);
  });

  test(
    'where a page is left changes no tab: it is told to nobody, and kept through the next change',
    () async {
      final c = await launch();
      await c.read(openVaultProvider.notifier).createBuiltIn('One');
      await workspace(c);
      tabs(c).open(a);
      final before = await workspace(c), page = before.activeTab.current;
      var told = 0;
      c.listen(workspaceProvider, (_, _) => told++);
      tabs(c).setView(page.id, const EditorViewState(scrollOffset: 120));
      await pumpEventQueue();
      expect(told, 0);
      expect(await workspace(c), same(before));
      expect(tabs(c).viewOf(page).scrollOffset, 120);
      tabs(c).setView(9999, const EditorViewState(scrollOffset: 5)); // No such page.

      tabs(c)
        ..open(b)
        ..goBack();
      expect((await workspace(c)).activeTab.current.view.scrollOffset, 120);
      await tabs(c).flush(); // Written before the test's folder goes.
    },
  );

  test('a switch keeps each vault’s tabs', () async {
    final c = await launch();
    await c.read(openVaultProvider.notifier).createBuiltIn('One');
    await workspace(c);
    tabs(c).open(a);
    await c.read(openVaultProvider.notifier).createBuiltIn('Two');
    expect(currents(await workspace(c)), [Destination.home]);
    tabs(c).open(b, newTab: true);

    final one = (await c.read(vaultRegistryProvider.future)).vaults.firstWhere((v) => v.name == 'One');
    await c.read(openVaultProvider.notifier).open(one);
    expect(currents(await workspace(c)), [a]);
  });

  test('tabs follow a note or folder moved in the vault', () async {
    final c = await launch();
    await c.read(openVaultProvider.notifier).createBuiltIn('One');
    final vault = (await session(c)).vault;
    await vault.writeText(VaultPath('Projects/a.md'), '# A');
    await workspace(c);
    tabs(c).open(NoteDestination(VaultPath('Projects/a.md'), anchor: 'A'));
    await vault.move(VaultPath('Projects'), VaultPath('Archive/2026'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect((await workspace(c)).current, NoteDestination(VaultPath('Archive/2026/a.md'), anchor: 'A'));
    // Let the save and the index settle before the temporary folders go.
    await Future<void>.delayed(WorkspaceNotifier.saveDelay * 2);
  });

  test('on a phone every page opens in the active tab, stacked from Home', () async {
    final c = await launch();
    c.read(phoneHistoryProvider.notifier).set(true);
    tabs(c).open(a);
    tabs(c).open(b, newTab: true);
    tabs(c).openInNewTab(a);
    var ws = await workspace(c);
    expect(ws.tabs, hasLength(1));
    expect([for (final e in ws.activeTab.history) e.destination], [Destination.home, a, b, a]);
    tabs(c).goHome();
    ws = await workspace(c);
    expect([for (final e in ws.activeTab.history) e.destination], [Destination.home]);
  });

  test('without a vault the workspace is one Home tab', () async {
    final c = await launch();
    expect(currents(await workspace(c)), [Destination.home]);
  });
}
