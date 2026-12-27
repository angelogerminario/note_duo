// The library in the sidebar: the file tree opens folders and files and filters by name; its
// menus rename (links follow), move, duplicate and trash; rows drag onto folders; New Note
// and New Folder; a read-only vault offers no writes. Mock files in memory.
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart';

import '../../platform/external_drop_test.dart' show dragAt, filesDrop, pngDrop, sendDrop;
import '../../shell/support.dart';

Finder _row(String path) => find.byKey(ValueKey('sidebar-file-$path'));

/// Lets the vault's listing catch up after a change (it waits for a burst to end).
Future<void> _relisted(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

/// Holds [path]'s row still and lets go: its menu.
Future<void> _menuOf(WidgetTester tester, String path) async {
  await tester.longPress(_row(path));
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

// The vault is read in the test's own (fake) zone, not in `runAsync`: the vault runs its
// operations one after another on a chain of futures, and a link of that chain made in the
// real zone completes on the real event loop, which never turns while the test pumps.
Future<String> _read(WidgetTester tester, String path) => sessionOf(tester).vault.readText(VaultPath(path));

Future<bool> _exists(WidgetTester tester, String path) => sessionOf(tester).vault.exists(VaultPath(path));

void main() {
  final notes = {
    'Ideas.md': '# Ideas\n\nSee [[Plan]].',
    'Projects/Plan.md': '# Plan',
    'Projects/Budget.md': '# Budget',
    'Projects/Notes/Deep.md': '# Deep',
    'Archive/Old.md': '# Old',
  };

  testWidgets('the tree opens folders and files; a search shows results in its place', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    expect(_row('Archive'), findsOneWidget);
    expect(_row('Projects'), findsOneWidget);
    expect(_row('Ideas.md'), findsOneWidget);
    expect(_row('Projects/Plan.md'), findsNothing);
    // Folders first.
    expect(tester.getTopLeft(_row('Projects')).dy, lessThan(tester.getTopLeft(_row('Ideas.md')).dy));

    await tester.tap(sidebarRow('sidebar-file-Projects'));
    await tester.pumpAndSettle();
    expect(_row('Projects/Plan.md'), findsOneWidget);
    expect(_row('Projects/Notes'), findsOneWidget);
    expect(_row('Projects/Notes/Deep.md'), findsNothing);

    await tester.tap(sidebarRow('sidebar-file-Projects/Plan.md'));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Plan');
    expect(treeRowSelected(tester, 'Projects/Plan.md'), isTrue);
    await closeApp(tester);
  });

  testWidgets('rename from a row’s menu: links follow, so does the open tab', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    await tester.tap(sidebarRow('sidebar-file-Projects'));
    await tester.pumpAndSettle();
    tabsOf(tester).open(note('Projects/Plan.md'), newTab: true);
    await tester.pumpAndSettle();

    await _menuOf(tester, 'Projects/Plan.md');
    await _pick(tester, 'menu-rename');
    expect(find.byKey(const Key('rename-dialog')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('rename-field')), 'Roadmap');
    await _pick(tester, 'rename-confirm');
    await _relisted(tester);

    expect(_row('Projects/Roadmap.md'), findsOneWidget);
    expect(_row('Projects/Plan.md'), findsNothing);
    expect(await _read(tester, 'Ideas.md'), '# Ideas\n\nSee [[Roadmap]].');
    expect(workspaceOf(tester).activeTab.destination, note('Projects/Roadmap.md'));

    // A name already taken: an alert, nothing changed.
    await _menuOf(tester, 'Projects/Roadmap.md');
    await _pick(tester, 'menu-rename');
    await tester.enterText(find.byKey(const Key('rename-field')), 'Budget');
    await _pick(tester, 'rename-confirm');
    expect(find.byKey(const Key('file-error')), findsOneWidget);
    expect(find.text('“Budget.md” already exists.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(await _exists(tester, 'Projects/Roadmap.md'), isTrue);
    await closeApp(tester);
  });

  testWidgets('Move To, Duplicate and Move to Trash from a row’s menu', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);

    await _menuOf(tester, 'Ideas.md');
    await _pick(tester, 'menu-move');
    expect(find.byKey(const Key('move-to')), findsOneWidget);
    expect(find.byKey(const ValueKey('move-to-Projects/Notes')), findsOneWidget);
    await _pick(tester, 'move-to-Archive');
    await _relisted(tester);
    expect(await _exists(tester, 'Archive/Ideas.md'), isTrue);
    expect(_row('Ideas.md'), findsNothing);

    await tester.tap(sidebarRow('sidebar-file-Archive'));
    await tester.pumpAndSettle();
    await _menuOf(tester, 'Archive/Old.md');
    await _pick(tester, 'menu-duplicate');
    await _relisted(tester);
    expect(_row('Archive/Old copy.md'), findsOneWidget);
    expect(await _read(tester, 'Archive/Old copy.md'), '# Old');

    await _menuOf(tester, 'Archive/Old copy.md');
    await _pick(tester, 'menu-trash');
    expect(find.byKey(const Key('trash-dialog')), findsNothing, reason: 'a file goes at once');
    await _relisted(tester);
    expect(_row('Archive/Old copy.md'), findsNothing);
    expect(await sessionOf(tester).vault.fs.stat('.trash/Old copy.md'), isNotNull);
    await closeApp(tester);
  });

  testWidgets('a held row drags onto a folder to move there', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    final drag = await tester.startGesture(tester.getCenter(_row('Ideas.md')));
    await tester.pump(const Duration(milliseconds: 600)); // the hold
    await drag.moveTo(tester.getCenter(_row('Archive')) + const Offset(0, 4));
    await tester.pump();
    await drag.moveBy(const Offset(4, 0));
    await tester.pump();
    await drag.up();
    await _relisted(tester);
    expect(await _exists(tester, 'Archive/Ideas.md'), isTrue);
    expect(_row('Ideas.md'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('files dropped from another app on a folder are copied into it (internal 48)', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    await sendDrop(tester, 'drop', pngDrop(tester.getCenter(_row('Archive'))));
    await _relisted(tester);
    final added = (await sessionOf(tester).vault.allItems()).map((i) => i.path.value);
    expect(added.where((p) => p.startsWith('Archive/Pasted image ') && p.endsWith('.png')), hasLength(1));
    await closeApp(tester);
  });

  testWidgets('beside the rows files go to the vault; a taken name is kept apart, a hostile one stays in', (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    final area = tester.getRect(find.byKey(const Key('library-drop-area')));
    final empty = area.bottomCenter - const Offset(0, 12);
    expect(await sendDrop(tester, 'over', dragAt(empty, files: 3)), isTrue);
    expect(find.text('Add 3 files to the vault'), findsOneWidget);
    expect(await sendDrop(tester, 'over', dragAt(tester.getCenter(_row('Archive')))), isTrue);
    expect(find.text('Add to Archive'), findsOneWidget);
    expect(await sendDrop(tester, 'over', dragAt(empty, text: true)), isFalse);
    expect(find.text('Only files can go here'), findsOneWidget);

    await sendDrop(
      tester,
      'drop',
      filesDrop(empty, ['Ideas.md', '../../out.md', 'Archive/up.md', '.git', 'Data.zip']),
    );
    await _relisted(tester);
    expect(find.textContaining('Hidden files can’t be added'), findsOneWidget, reason: '.git can’t come in');
    expect(await _exists(tester, 'Ideas 1.md'), isTrue);
    expect(await _exists(tester, 'Data.zip'), isTrue);
    final all = (await sessionOf(tester).vault.allItems()).map((i) => i.path.value);
    expect(all.where((p) => p.contains('out.md')), isEmpty);
    expect(all, contains('Archive up.md'), reason: 'a name is one name, never a path');
    await tester.pump(const Duration(seconds: 6)); // the notice goes
    await closeApp(tester);
  });

  testWidgets('a photo that takes long shows it is being added, then where it went', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    final at = tester.getCenter(_row('Archive'));
    await sendDrop(tester, 'drop', {...dragAt(at), 'id': 1});
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Adding 1 file to Archive…'), findsOneWidget);
    await sendDrop(tester, 'content', {
      'id': 1,
      'files': filesDrop(at, ['Cat.png'])['files'],
    });
    await _relisted(tester);
    expect(find.byKey(const Key('drop-working')), findsNothing);
    expect(find.text('Added Cat.png to Archive'), findsOneWidget);
    expect(await _exists(tester, 'Archive/Cat.png'), isTrue);

    await sendDrop(tester, 'drop', {...dragAt(at), 'id': 2});
    await sendDrop(tester, 'content', {
      'id': 2,
      'failed': ['Dog.png'],
    });
    await _relisted(tester);
    expect(find.textContaining('Couldn’t add Dog.png'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await closeApp(tester);
  });

  testWidgets('with a mouse a row drags at once; the Files header takes it to the root', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    await tester.tap(sidebarRow('sidebar-file-Projects'));
    await tester.pumpAndSettle();
    final drag = await tester.startGesture(
      tester.getCenter(_row('Projects/Plan.md')),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(0, -20));
    await tester.pump();
    await drag.moveTo(tester.getCenter(find.byKey(const Key('files-header'))));
    await tester.pump();
    await drag.moveBy(const Offset(4, 0));
    await tester.pump();
    await drag.up();
    await _relisted(tester);
    expect(await _exists(tester, 'Plan.md'), isTrue);
    expect(await _read(tester, 'Ideas.md'), '# Ideas\n\nSee [[Plan]].');
    await closeApp(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('New Note opens it; New Folder asks for its name', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    await _pick(tester, 'files-menu');
    await _pick(tester, 'menu-new-note');
    await _relisted(tester);
    expect(pageTitle(tester), 'Untitled');
    expect(await _exists(tester, 'Untitled.md'), isTrue);

    await _pick(tester, 'files-menu');
    await _pick(tester, 'menu-new-folder');
    expect(find.byKey(const Key('rename-dialog')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('rename-field')), 'Inbox');
    await _pick(tester, 'rename-confirm');
    await _relisted(tester);
    expect(_row('Inbox'), findsOneWidget);
    expect(_row('New folder'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a read-only vault (a folder picked in Files) offers no writes', (tester) async {
    const picked = VaultRecord(id: 'a', kind: VaultKind.folder, name: 'Picked', bookmark: 'bm');
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      MemoryVaultRegistryStore(const VaultList([picked], 'a')),
      sidebarFirst: true,
      size: treeWindow,
    );
    expect(find.text('Read-only'), findsWidgets);
    expect(find.byKey(const Key('files-menu')), findsNothing);
    await tester.longPress(_row('Ideas.md'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('menu-open-new-tab')), findsOneWidget);
    expect(find.byKey(const Key('menu-rename')), findsNothing);
    expect(find.byKey(const Key('menu-trash')), findsNothing);
    await _pick(tester, 'menu-open-new-tab');
    expect(workspaceOf(tester).tabs, hasLength(2));
    expect(pageTitle(tester), 'Ideas');
    await closeApp(tester);
  });
}
