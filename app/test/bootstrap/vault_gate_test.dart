// The bootstrap screens on a fake host: first launch, the vault's home, the vault panel
// (switch, add, remove), a vault that fails to open, the developer menu.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FLucideIcons;
import 'package:note_duo/services/services.dart';

import 'support.dart';

void main() {
  testWidgets('first launch offers the locations; a new vault opens on its home', (tester) async {
    final host = FakeVaultHost();
    final store = MemoryVaultRegistryStore();
    await pumpNoteDuo(tester, host, store);
    expect(find.byKey(const Key('first-launch')), findsOneWidget);
    expect(find.byKey(const Key('open-settings')).hitTestable(), findsOneWidget);
    for (final kind in VaultKind.values) {
      expect(find.byKey(Key('vault-kind-${kind.name}')), findsOneWidget);
    }

    await tester.tap(find.byKey(const Key('vault-kind-builtIn'))); // this device's page
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('vault-name')), 'Notes');
    await tester.tap(find.byKey(const Key('vault-create')));
    await tester.pumpAndSettle();
    expect(
      find.text('Notes', skipOffstage: false),
      findsWidgets,
      reason: 'the vault open (its name in the sidebar)',
    );
    expect(find.byKey(const Key('vault-status')), findsOneWidget);
    expect(find.text('0 notes'), findsOneWidget);
    expect(store.list.current?.name, 'Notes');
    await closeApp(tester);
  });

  testWidgets('on the folded Duo the first screen has the whole width under the camera', (tester) async {
    tester.view.padding = FakeViewPadding(right: 84 * tester.view.devicePixelRatio);
    addTearDown(tester.view.resetPadding);
    await pumpNoteDuo(tester, FakeVaultHost(), MemoryVaultRegistryStore(), size: const Size(461, 669));
    final create = tester.getRect(find.byKey(const Key('vault-kind-builtIn')));
    expect(create.center.dx, moreOrLessEquals(461 / 2, epsilon: 1), reason: 'as much room at both sides');
    await closeApp(tester);
  });

  testWidgets('a kind opens its own page, with a way back', (tester) async {
    await pumpNoteDuo(tester, FakeVaultHost(), MemoryVaultRegistryStore());
    expect(find.byKey(const Key('vault-name')), findsNothing);
    await tester.tap(find.byKey(const Key('vault-kind-builtIn')));
    await tester.pumpAndSettle();
    expect(find.text('New Vault'), findsOneWidget);
    expect(find.byKey(const Key('vault-kinds')), findsNothing);
    expect(find.byKey(const Key('vault-mock-notes')), findsNothing, reason: 'the developer\'s: in Settings');

    await tester.tap(find.byKey(const Key('panel-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('vault-kinds')), findsOneWidget);
    expect(find.byKey(const Key('vault-name')), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a folder\'s card goes to the picker; without one it is off and says so', (tester) async {
    final host = FakeVaultHost()
      ..nextPick = vaultB
      ..canPickFolder = false;
    final store = MemoryVaultRegistryStore();
    final folder = find.byKey(const Key('vault-kind-folder'));
    await pumpNoteDuo(tester, host, store);
    expect(find.descendant(of: folder, matching: find.textContaining('Not available')), findsOneWidget);
    await tester.tap(folder);
    await tester.pumpAndSettle();
    expect(store.list.current, isNull);
    await closeApp(tester);

    host.canPickFolder = true;
    await pumpNoteDuo(tester, host, store);
    await tester.tap(folder);
    await tester.pumpAndSettle();
    expect(store.list.current?.id, 'b');
    await closeApp(tester);
  });

  testWidgets('Settings › About fills a new vault with the test vault, before there is any vault', (
    tester,
  ) async {
    final host = FakeVaultHost();
    await pumpNoteDuo(tester, host, MemoryVaultRegistryStore(), size: const Size(1100, 900));
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-nav-about')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('vault-mock-notes')));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('vault-kind-builtIn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('vault-mock-notes-on')), findsOneWidget, reason: 'said where it happens');
    await tester.tap(find.byKey(const Key('vault-create')));
    await tester.pumpAndSettle();
    expect(find.text('3 notes'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the vault\'s name opens the vault list: it switches, adds and '
      'removes; its header has one title, the page in front\'s', (tester) async {
    const vaultD = VaultRecord(id: 'd', kind: VaultKind.builtIn, name: 'Delta', folderName: 'Delta');
    final host = FakeVaultHost();
    final store = MemoryVaultRegistryStore(const VaultList([vaultA, vaultB, vaultD], 'a'));
    await pumpNoteDuo(tester, host, store);
    expect(find.text('Alpha', skipOffstage: false), findsWidgets);
    final header = find.byKey(const Key('sheet-header'));
    Finder inHeader(String text) => find.descendant(of: header, matching: find.text(text));

    // The vault's name at the top of the sidebar opens the list itself (no menu).
    Future<void> openList() async {
      await tester.tap(find.byKey(const Key('open-vaults')));
      await tester.pumpAndSettle();
    }

    await openList();
    expect(inHeader('Vaults'), findsOneWidget);
    expect(find.text('Vaults'), findsOneWidget, reason: 'once, in the header');
    Finder inRow(String id, Finder what) => find.descendant(of: find.byKey(Key('vault-$id')), matching: what);
    expect(inRow('a', find.byIcon(FLucideIcons.check)), findsOneWidget, reason: 'the open one is ticked');
    expect(inRow('d', find.byIcon(FLucideIcons.check)), findsNothing);
    expect(inRow('a', find.text('On this phone · 0 notes')), findsOneWidget, reason: 'where, and how much');
    expect(inRow('d', find.text('On this phone')), findsOneWidget);
    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();
    expect(header, findsNothing);
    expect(store.list.currentId, 'b');

    // (Not back to Alpha: a vault just closed opens once its close is done, which fake time
    // never finishes.)
    await openList();
    await tester.tap(find.text('Delta'));
    await tester.pumpAndSettle();
    expect(store.list.currentId, 'd');

    await openList();
    // Alpha's menu: remove it from the list.
    // (The list's, not the page's ⋯ under the sheet: the phone's page stays under the sidebar.)
    await tester.tap(find.byKey(const Key('vault-menu-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove…'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Keep them there, or delete them too?'),
      findsOneWidget,
      reason: 'asked first',
    );
    await tester.tap(find.byKey(const Key('vault-remove-cancel')));
    await tester.pumpAndSettle();
    expect(store.list.vaults, hasLength(3), reason: 'Cancel keeps it');
    await tester.tap(find.byKey(const Key('vault-menu-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove…'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('vault-remove-confirm')));
    await tester.pumpAndSettle();
    expect(store.list.vaults, [vaultB, vaultD]);
    expect(host.forgotten, ['a']);
    expect(host.filesDeleted, isEmpty, reason: 'only off the list');

    // Beta with its files: asked once more first.
    Future<void> deleteBeta(String answer) async {
      for (final step in [
        find.byKey(const Key('vault-menu-b')),
        find.text('Remove…'),
        find.byKey(const Key('vault-remove-files')),
        find.byKey(Key(answer)),
      ]) {
        await tester.tap(step);
        await tester.pumpAndSettle();
      }
    }

    await deleteBeta('vault-delete-cancel');
    expect(store.list.vaults, [vaultB, vaultD]);
    expect(host.filesDeleted, isEmpty);
    await deleteBeta('vault-delete-confirm');
    expect(store.list.vaults, [vaultD]);
    expect(host.filesDeleted, ['b']);

    // Add Vault, then this device's page: the header says where it is, the way back beside.
    await tester.tap(find.byKey(const Key('vault-add')));
    await tester.pumpAndSettle();
    expect(inHeader('Add Vault'), findsOneWidget);
    expect(find.text('Vaults'), findsNothing);
    await tester.tap(find.byKey(const Key('vault-kind-builtIn')));
    await tester.pumpAndSettle();
    expect(inHeader('New Vault'), findsOneWidget);
    expect(find.text('Add Vault'), findsNothing, reason: 'one title at a time');
    expect(find.text('New Vault'), findsOneWidget);
    await tester.tap(find.byKey(const Key('panel-back')));
    await tester.pumpAndSettle();
    expect(inHeader('Add Vault'), findsOneWidget);
    await tester.tap(find.byKey(const Key('panel-back')));
    await tester.pumpAndSettle();
    expect(inHeader('Vaults'), findsOneWidget);
    expect(find.byKey(const Key('panel-back')), findsNothing, reason: 'the first page: × only');

    await tester.tap(find.byKey(const Key('vault-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('vault-kind-builtIn')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('vault-name')), 'Gamma');
    await tester.testTextInput.receiveAction(TextInputAction.done); // Return creates it
    await tester.pumpAndSettle();
    expect(header, findsNothing);
    expect(store.list.current?.name, 'Gamma');
    expect(find.text('Gamma'), findsWidgets);
    await closeApp(tester);
  });

  testWidgets('a vault the list fails to open says why in it', (tester) async {
    final host = FakeVaultHost()..failing.add('b');
    final store = MemoryVaultRegistryStore(const VaultList([vaultA, vaultB], 'a'));
    await pumpNoteDuo(tester, host, store);
    await tester.tap(find.byKey(const Key('open-vaults')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();
    expect(find.text('The vault didn’t open'), findsOneWidget);
    expect(find.textContaining('“Beta”'), findsOneWidget);
    expect(store.list.currentId, 'a');
    await closeApp(tester);
  });

  testWidgets('a vault that fails to open says why and offers the others', (tester) async {
    final host = FakeVaultHost()..failing.add('a');
    final store = MemoryVaultRegistryStore(const VaultList([vaultA, vaultB], 'a'));
    await pumpNoteDuo(tester, host, store);
    expect(find.byKey(const Key('vault-open-failed')), findsOneWidget);
    expect(find.text('“Alpha” didn’t open'), findsOneWidget);
    expect(find.text('The folder “Alpha” is gone.'), findsOneWidget);
    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('vault-status')), findsOneWidget);
    expect(store.list.currentId, 'b');
    await closeApp(tester);
  });

  testWidgets('a folder that can’t be reached opens again once it is picked on the same page', (
    tester,
  ) async {
    const path = '/picked/Notes';
    const folder = VaultRecord(id: 'f', kind: VaultKind.folder, name: 'Notes', bookmark: 'old', path: path);
    final host = FakeVaultHost()
      ..failing.add('old')
      ..nextPick = const VaultRecord(
        id: 'g',
        kind: VaultKind.folder,
        name: 'Notes',
        bookmark: 'new',
        path: path,
      );
    final store = MemoryVaultRegistryStore(const VaultList([folder], 'f'));
    await pumpNoteDuo(tester, host, store);
    expect(find.byKey(const Key('vault-open-failed')), findsOneWidget);
    await tester.tap(find.byKey(const Key('vault-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('vault-kind-folder')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('vault-status')), findsOneWidget);
    expect(store.list, VaultList([folder.copyWith(bookmark: 'new')], 'f'));
    expect(host.filesDeleted, isEmpty);
    await closeApp(tester);
  });

  testWidgets('the App Store build has no developer rows in Settings › About', (tester) async {
    await pumpNoteDuo(
      tester,
      FakeVaultHost(),
      MemoryVaultRegistryStore(),
      overrides: [developerRowsProvider.overrideWithValue(false)],
    );
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-licenses'), skipOffstage: false), findsOneWidget);
    expect(find.byKey(const Key('open-gallery'), skipOffstage: false), findsNothing);
    expect(find.byKey(const Key('vault-mock-notes'), skipOffstage: false), findsNothing);
    await closeApp(tester);
  });

  testWidgets('before a vault opens, Settings has the app part and opens the design gallery', (tester) async {
    await pumpNoteDuo(tester, FakeVaultHost(), MemoryVaultRegistryStore());
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();
    expect(find.text('Current Vault'), findsNothing);
    expect(find.text('App'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('open-gallery')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-gallery')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('design-gallery')), findsOneWidget);
    await tester.tap(find.byKey(const Key('gallery-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-root')), findsOneWidget, reason: 'the gallery opens over Settings');
    await tester.tap(find.byKey(const Key('settings-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('first-launch')), findsOneWidget);
    await closeApp(tester);
  });
}
