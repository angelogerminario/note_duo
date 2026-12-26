// Folder icons and colours: a folder's menu › Icon and Color… opens a panel of colours and
// searchable Lucide icons; a pick is written to the folder's hidden `.noteduo-folder.json` and the
// tree draws it; Reset deletes it; a look changed elsewhere shows; a read-only vault offers none.
// Mock files in memory.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart';

import '../../shell/support.dart';

Finder _key(String key) => find.byKey(Key(key));

/// The folder icon of [path]'s row in the tree.
Icon _rowIcon(WidgetTester tester, String path) => tester.widget<Icon>(
  find.descendant(of: find.byKey(ValueKey('sidebar-file-$path')), matching: find.byType(Icon)).first,
);

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// Lets the looks be read again after a change (they wait for a burst to end).
Future<void> _reread(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

Future<FolderLook?> _look(WidgetTester tester, String folder) async =>
    (await sessionOf(tester).vault.folderLooks())[VaultPath(folder)];

void main() {
  group('icons and colours', () {
    test('every Lucide icon by name; the search finds old names and puts starts first', () {
      expect(lucideIcons['folder'], FLucideIcons.folder);
      expect(lucideIcons['home'], FLucideIcons.house, reason: 'an old name still resolves');
      expect(lucideIconNames, hasLength(greaterThan(1500)));
      expect(lucideIconNames, isNot(contains('home')), reason: 'one name per icon');
      expect(searchIcons(''), same(lucideIconNames));
      expect(searchIcons('home'), contains('house'));
      final hearts = searchIcons('folder heart');
      expect(hearts.first, 'folder-heart');
      expect(searchIcons('heart').takeWhile((n) => n.startsWith('heart')), isNotEmpty);
      expect(searchIcons('zzzz'), isEmpty);
      expect([
        for (final n in suggestedFolderIcons)
          if (lucideIcons[n] == null) n,
      ], isEmpty);
      expect(sameIcon('home', 'house'), isTrue);
      expect(sameIcon('home', 'folder'), isFalse);
    });

    test('a look drawn: the icon by name, a colour by name or hex', () {
      const named = NamedColors(Brightness.light);
      expect(folderIcon(null), FLucideIcons.folder);
      expect(folderIcon(const FolderLook(icon: 'nope')), FLucideIcons.folder);
      expect(folderIcon(const FolderLook(icon: 'book-open')), FLucideIcons.bookOpen);
      expect(folderColor(const FolderLook(color: 'blue'), named), named.blue);
      expect(folderColor(const FolderLook(color: '#3366ff'), named), const Color(0xFF3366FF));
      expect(folderColor(const FolderLook(color: 'mauve'), named), isNull);
      expect(folderColor(null, named), isNull);
    });
  });

  final notes = {'Projects/Plan.md': '# Plan', 'Inbox/Later.md': '# Later', 'Ideas.md': '# Ideas'};

  testWidgets('an open folder’s line: its colour, a plain one without; one per level', (tester) async {
    final host = await hostWith({'Work/Deep/Plan.md': '# Plan', 'Work/A.md': '# A', 'Inbox/Later.md': '# L'});
    await pumpNoteDuo(tester, host, alphaOpen(), sidebarFirst: true, size: treeWindow);
    await sessionOf(tester).vault.setFolderLook(VaultPath('Work'), const FolderLook(color: 'red'));
    await _reread(tester);
    for (final folder in ['Work', 'Work/Deep', 'Inbox']) {
      await _tap(tester, 'sidebar-file-$folder');
    }
    List<Color?> lines(String path) => [
      for (final line
          in tester
              .widget<SidebarRowSlot>(
                find.ancestor(of: _key('sidebar-file-$path'), matching: find.byType(SidebarRowSlot)),
              )
              .lines)
        line.color,
    ];
    expect(lines('Work'), isEmpty, reason: 'the folder’s own row');
    expect(lines('Inbox/Later.md'), [null]);
    final [mine, plain] = lines('Work/Deep/Plan.md');
    expect(plain, isNull);
    final red = folderColor(const FolderLook(color: 'red'), const NamedColors(Brightness.light))!;
    expect(mine!.withValues(alpha: 1), red);
    expect(lines('Work/A.md'), [mine]);
    await closeApp(tester);
  });

  testWidgets('Icon and Color…: a colour, an icon, Reset; the tree draws each', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    await tester.longPress(find.byKey(const ValueKey('sidebar-file-Projects')));
    await tester.pumpAndSettle();
    await _tap(tester, 'menu-folder-look');
    expect(_key('folder-look'), findsOneWidget);
    expect(tester.widget<Icon>(_key('folder-look-preview')).icon, FLucideIcons.folder);
    expect(_key('folder-icon-rocket'), findsOneWidget, reason: 'suggested, at the top');

    await _tap(tester, 'folder-color-blue');
    await _reread(tester);
    expect(await _look(tester, 'Projects'), const FolderLook(color: 'blue'));
    final named = tester.element(_key('folder-look')).tokens.named;
    expect(tester.widget<Icon>(_key('folder-look-preview')).color, named.blue);

    await tester.enterText(_key('folder-icon-search'), 'book open');
    await tester.pumpAndSettle();
    expect(_key('folder-icon-none'), findsNothing);
    await _tap(tester, 'folder-icon-book-open');
    await _reread(tester);
    expect(await _look(tester, 'Projects'), const FolderLook(icon: 'book-open', color: 'blue'));
    await tester.enterText(_key('folder-icon-search'), 'zzzz');
    await tester.pumpAndSettle();
    expect(_key('folder-icon-none'), findsOneWidget);

    // The tree behind the panel.
    expect(_rowIcon(tester, 'Projects').icon, FLucideIcons.bookOpen);
    expect(_rowIcon(tester, 'Projects').color, named.blue);
    expect(_rowIcon(tester, 'Inbox').icon, FLucideIcons.folder);

    await _tap(tester, 'folder-look-reset');
    await _reread(tester);
    expect(await _look(tester, 'Projects'), isNull);
    expect(await sessionOf(tester).vault.exists(VaultPath('Projects/.noteduo-folder.json')), isFalse);
    expect(_rowIcon(tester, 'Projects').icon, FLucideIcons.folder);
    expect(_rowIcon(tester, 'Projects').color, isNull);
    await closeApp(tester);
  });

  testWidgets('＋ opens the pad: the colour picked is written as hex and kept on the device', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    await tester.longPress(find.byKey(const ValueKey('sidebar-file-Inbox')));
    await tester.pumpAndSettle();
    await _tap(tester, 'menu-folder-look');
    await _tap(tester, 'folder-color-add');
    expect(_key('folder-color-pad'), findsOneWidget);
    await tester.drag(_key('folder-color-pad'), const Offset(30, 10));
    await _reread(tester);
    final hex = (await _look(tester, 'Inbox'))?.color;
    expect(hex, matches(RegExp(r'^#[0-9A-F]{6}$')));
    final container = ProviderScope.containerOf(tester.element(_key('folder-look')));
    final prefs = await container.read(devicePreferencesProvider.future);
    expect(prefs.get(customColorsPreference).first, hex);
    expect(_key('folder-color-$hex'), findsOneWidget, reason: 'offered again among the custom ones');
    await closeApp(tester);
  });

  testWidgets('a look written elsewhere (sync, another app) shows; a read-only vault offers none', (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    final vault = sessionOf(tester).vault;
    await vault.fs.write(
      'Inbox/.noteduo-folder.json',
      encodeText('{"version": 1, "icon": "inbox", "color": "red"}'),
    );
    await vault.pollNow();
    await _reread(tester);
    expect(_rowIcon(tester, 'Inbox').icon, FLucideIcons.inbox);
    await closeApp(tester);

    const picked = VaultRecord(id: 'a', kind: VaultKind.folder, name: 'Picked', bookmark: 'bm');
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      MemoryVaultRegistryStore(const VaultList([picked], 'a')),
      sidebarFirst: true,
      size: treeWindow,
    );
    await tester.longPress(find.byKey(const ValueKey('sidebar-file-Projects')));
    await tester.pumpAndSettle();
    expect(_key('menu-folder-look'), findsNothing);
    await closeApp(tester);
  });
}
