// Simulator only (scripts/test-ui.sh) — never run against a real vault. Tabs, history
// menus and the path on the test vault (mock files only), and the tabs coming back after a
// restart, kept on the device, outside the vault.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../support.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('tabs, history and the path; the tabs come back after a restart', (tester) async {
    final root = await Directory.systemTemp.createTemp('note-duo-it-');
    addTearDown(() => root.delete(recursive: true));
    final dirs = AppDirectories.under(root.path);
    await dirs.ensure();
    Future<void> launch() => tester.pumpWidget(
      ProviderScope(
        overrides: [appDirectoriesProvider.overrideWith((ref) async => dirs), noNotifications],
        child: const NoteDuoApp(),
      ),
    );
    ProviderContainer container() => ProviderScope.containerOf(tester.element(find.byType(NoteDuoApp)));
    List<String> titles() => [
      for (final t in container().read(workspaceProvider).requireValue.tabs) t.destination.title,
    ];

    await launch();
    await pumpUntil(tester, find.byKey(const Key('first-launch')));
    await createMockVault(tester);
    await showPage(tester);
    await pumpUntilIndexed(tester, await mockFileCount());
    await tester.pumpAndSettle();
    await shot(tester, 'workspace-home');

    // The first file in the home list opens in the tab.
    final first = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('home-file-'),
    );
    await tester.tap(first.first);
    await pumpUntil(tester, find.byKey(const Key('note-view')));
    await tester.pumpAndSettle();
    await shot(tester, 'workspace-note');

    // A new tab, two notes of one folder in it: Home → A → B.
    final duo = [VaultPath('Projects/Duo/Duo launch.md'), VaultPath('Projects/Duo/Launch meeting.md')];
    final (a, b) = (duo[0], duo[1]);
    // A phone has ‹ and ⋯ over a note and no tabs (internal 1183): every page opens in the one
    // tab, stacked.
    final phone = find.byKey(const Key('phone-buttons')).evaluate().isNotEmpty;
    if (!phone) {
      await tester.tap(find.byKey(const Key('tab-new')));
      await tester.pumpAndSettle();
    }
    container().read(workspaceProvider.notifier)
      ..open(NoteDestination(a))
      // From a link in a: a phone's ‹ and its list go back there (internal 1218).
      ..open(NoteDestination(b), from: NoteDestination(a));
    await pumpUntil(tester, find.byKey(const Key('note-view')));
    await tester.pumpAndSettle();
    expect(titles(), hasLength(phone ? 1 : 2));
    await shot(tester, 'workspace-tabs');

    // The menu's bloom: support.dart's pumpMenu.
    await tester.longPress(find.byKey(const Key('tab-back')));
    await pumpMenu(tester);
    await shot(tester, 'workspace-history-menu');
    final back = find.byKey(const Key('back-menu'));
    await tester.tap(find.descendant(of: back, matching: find.text(a.stem)));
    await pumpMenu(tester);
    await tester.pumpAndSettle();
    expect(titles().last, a.stem);

    if (phone) {
      // ⋯'s menu (internal 1083): its folder line shows the note in the sidebar, the folder open.
      await tester.tap(find.byKey(const Key('phone-more')));
      await pumpMenu(tester);
      await shot(tester, 'workspace-title-menu');
      await tester.tap(find.byKey(const Key('title-menu-folder')));
      await tester.pumpAndSettle();
      final row = find.byKey(ValueKey('sidebar-file-${b.value}'));
      await reveal(tester, row);
      await tester.tap(find.descendant(of: row, matching: find.byType(Text)).first);
      await tester.pumpAndSettle();
    } else {
      // The folder's own menu: its crumb, or behind the … where the path doesn't fit.
      final crumb = find.byKey(const ValueKey('crumb-Projects/Duo'));
      if (crumb.evaluate().isEmpty) {
        await tester.tap(find.byKey(const Key('crumb-more')));
        await pumpMenu(tester);
        await tester.tap(find.byKey(const ValueKey('path-menu-Projects/Duo')));
      } else {
        await tester.tap(crumb);
      }
      await pumpUntil(tester, find.byKey(const Key('folder-menu')));
      await pumpMenu(tester);
      await shot(tester, 'workspace-folder-menu');
      final folder = find.byKey(const Key('folder-menu'));
      final item = find.descendant(of: folder, matching: find.text(b.stem));
      // The menu scrolls (the folder holds many notes): the item to the middle, clear of the
      // arrows over the list's edges.
      await Scrollable.ensureVisible(tester.element(item), alignment: 0.5);
      await pumpMenu(tester);
      await tester.tap(item);
      await pumpMenu(tester);
      await tester.pumpAndSettle();
    }
    expect(titles().last, b.stem);

    if (!phone) {
      await tester.longPress(find.byKey(ValueKey('tab-title-${_active(container()).id}')));
      await pumpMenu(tester);
      await shot(tester, 'workspace-tab-menu');
      await tester.tap(find.text('New Tab'));
      await pumpMenu(tester);
      await tester.pumpAndSettle();
    }
    expect(titles(), hasLength(phone ? 1 : 3));
    await shot(tester, 'workspace-three-tabs');
    final before = titles();
    final vaultId = (await container().read(vaultRegistryProvider.future)).current!.id;

    // A restart: the tabs come back from the device; nothing about them is in the vault.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(File('${dirs.support}/workspaces/$vaultId.json').existsSync(), isTrue);
    final inVault = Directory('${dirs.documents}/Vault').listSync(recursive: true);
    expect(inVault.where((f) => f.path.toLowerCase().contains('workspace')), isEmpty);
    await launch();
    await showPage(tester);
    await pumpUntil(tester, find.byKey(Key(phone ? 'phone-buttons' : 'tab-new')));
    await tester.pumpAndSettle();
    expect(titles(), before);
    await shot(tester, 'workspace-restored');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

WorkspaceTab _active(ProviderContainer c) => c.read(workspaceProvider).requireValue.activeTab;
