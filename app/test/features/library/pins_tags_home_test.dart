// Pinned items, the tag tree and Home: pins kept in `.noteduo/bookmarks.json`, following
// renames, gone with the trash, reordered from their menu; tags with counts opening their
// page; Home's New tiles and recent notes. Mock files in memory.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/features/library/library.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../../layout_rules.dart';
import '../../shell/support.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _relisted(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

/// Holds the row keyed [key] still and lets go: its menu.
Future<void> _menuOf(WidgetTester tester, String key) async {
  await tester.longPress(_key(key));
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// The pinned paths as written in `.noteduo/bookmarks.json`.
Future<List<String>> _pinned(WidgetTester tester) async {
  final json = await sessionOf(tester).vault.readMetadata(BookmarkList.fileName);
  return [for (final b in BookmarkList.fromJson(json! as Map<String, Object?>).items) b.path.value];
}

void main() {
  final notes = {
    'Ideas.md': '# Ideas\n\nSee [[Plan]]. #area/sub',
    'Projects/Plan.md': '# Plan\n\nThe roadmap. #area',
    'Projects/Budget.md': '# Budget\n\n#money',
    'Archive/Old.md': '# Old',
  };

  testWidgets('pin from a row’s menu; pins follow a rename, reorder, unpin, go with the trash', (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    expect(_key('sidebar-pinned'), findsNothing, reason: 'nothing pinned: no section');

    await _menuOf(tester, 'sidebar-file-Ideas.md');
    await _pick(tester, 'menu-pin');
    await _menuOf(tester, 'sidebar-file-Projects');
    await _pick(tester, 'menu-pin');
    expect(_key('sidebar-pin-Ideas.md'), findsOneWidget);
    expect(_key('sidebar-pin-Projects'), findsOneWidget);
    expect(await _pinned(tester), ['Ideas.md', 'Projects']);

    // A pinned folder opens in place; a file in it opens in the tab.
    await tester.tap(sidebarRow('sidebar-pin-Projects'));
    await tester.pumpAndSettle();
    await tester.tap(sidebarRow('sidebar-pin-Projects/Plan.md'));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.destination, note('Projects/Plan.md'));

    // A rename takes the pin along.
    await _menuOf(tester, 'sidebar-file-Ideas.md');
    await _pick(tester, 'menu-rename');
    await tester.enterText(find.byKey(const Key('rename-field')), 'Thoughts');
    await _pick(tester, 'rename-confirm');
    await _relisted(tester);
    expect(_key('sidebar-pin-Thoughts.md'), findsOneWidget);
    expect(await _pinned(tester), ['Thoughts.md', 'Projects']);

    await _menuOf(tester, 'sidebar-pin-Projects');
    expect(_key('menu-pin-down'), findsNothing, reason: 'the last pin');
    await _pick(tester, 'menu-pin-up');
    expect(await _pinned(tester), ['Projects', 'Thoughts.md']);

    await _menuOf(tester, 'sidebar-pin-Projects');
    await _pick(tester, 'menu-unpin');
    expect(_key('sidebar-pin-Projects'), findsNothing);

    await _menuOf(tester, 'sidebar-pin-Thoughts.md');
    await _pick(tester, 'menu-trash');
    await _relisted(tester);
    expect(await _pinned(tester), isEmpty);
    expect(_key('sidebar-pinned'), findsNothing, reason: 'the last pin gone');
    await closeApp(tester);
  });

  testWidgets('pins written by an earlier version show; a read-only vault shows them, can’t change them', (
    tester,
  ) async {
    final host = await hostWith(notes);
    await host.files['a']!.createFolder('.noteduo');
    await host.files['a']!.write(
      '.noteduo/bookmarks.json',
      utf8.encode(
        '{\n  "items" : [\n    {\n      "id" : "A1",\n      "path" : "Archive/Old.md"\n    }\n  ]\n}',
      ),
    );
    const picked = VaultRecord(id: 'a', kind: VaultKind.folder, name: 'Picked', bookmark: 'bm');
    await pumpNoteDuo(
      tester,
      host,
      MemoryVaultRegistryStore(const VaultList([picked], 'a')),
      sidebarFirst: true,
      size: treeWindow,
    );
    expect(_key('sidebar-pinned'), findsOneWidget);
    expect(_key('sidebar-pin-Archive/Old.md'), findsOneWidget);
    await tester.longPress(_key('sidebar-pin-Archive/Old.md'));
    await tester.pumpAndSettle();
    expect(_key('menu-open-new-tab'), findsOneWidget);
    expect(_key('menu-unpin'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a read-only vault without pins has no Pinned section', (tester) async {
    const picked = VaultRecord(id: 'a', kind: VaultKind.folder, name: 'Picked', bookmark: 'bm');
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      MemoryVaultRegistryStore(const VaultList([picked], 'a')),
      sidebarFirst: true,
      size: treeWindow,
    );
    expect(_key('sidebar-pinned'), findsNothing);
    await tester.longPress(_key('sidebar-file-Ideas.md'));
    await tester.pumpAndSettle();
    expect(_key('menu-pin'), findsNothing);
    expect(await sessionOf(tester).vault.fs.stat('.noteduo/bookmarks.json'), isNull);
    await closeApp(tester);
  });

  testWidgets(
    'tags are badges, nested ones by their whole name; a tag opens its notes, nested tags’ included',
    (tester) async {
      await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
      expect(_key('sidebar-tags'), findsOneWidget);
      expect(_key('sidebar-tag-area'), findsOneWidget);
      expect(_key('sidebar-tag-area/sub'), findsOneWidget);
      expect(_key('sidebar-tag-money'), findsOneWidget);

      await tester.tap(sidebarRow('sidebar-tag-area'));
      await tester.pumpAndSettle();
      expect(workspaceOf(tester).activeTab.destination, const TagDestination('area'));
      expect(pageTitle(tester), '#area');
      expect(find.descendant(of: _key('tag-page'), matching: find.text('#area')), findsOneWidget);
      expect(_key('tag-note-Ideas.md'), findsOneWidget);
      expect(_key('tag-note-Projects/Plan.md'), findsOneWidget);
      expect(_key('tag-note-Projects/Budget.md'), findsNothing);
      await tester.tap(_key('tag-note-Projects/Plan.md'));
      await tester.pumpAndSettle();
      expect(pageTitle(tester), 'Plan');
      await closeApp(tester);
    },
  );

  testWidgets('Home: New tiles make a note and a folder; recent notes open', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: treeWindow);
    expect(find.text('Recent'), findsOneWidget);
    expect(_key('home-file-Archive/Old.md'), findsOneWidget);
    await tester.tap(_key('home-file-Projects/Budget.md'));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Budget');

    tabsOf(tester).goHome();
    await tester.pumpAndSettle();
    // The last tile, scrolled to where the row doesn't fit them all.
    await tester.ensureVisible(_key('home-new-folder'));
    await tester.pumpAndSettle();
    await tester.tap(_key('home-new-folder'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rename-dialog')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('rename-field')), 'Inbox');
    await _pick(tester, 'rename-confirm');
    expect(await sessionOf(tester).vault.exists(VaultPath('Inbox')), isTrue);

    await tester.ensureVisible(_key('home-new-note'));
    await tester.pumpAndSettle();
    await tester.tap(_key('home-new-note'));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Untitled');
    expect(await sessionOf(tester).vault.exists(VaultPath('Untitled.md')), isTrue);
    await closeApp(tester);
  });

  testWidgets(
    'Home: six New tiles of one size, each with its sketch, no vault name; recent notes as items (the list); the vault\'s status at the foot',
    (tester) async {
      await pumpNoteDuo(
        tester,
        await hostWith(notes),
        alphaOpen(),
        size: const Size(1200, 900),
        preferences: MemoryPreferencesStore({'recentLayout': 'list'}),
      );
      final home = find.byKey(const Key('home-page'));
      expect(find.descendant(of: home, matching: find.text('Alpha')), findsNothing);
      final tiles = [
        for (final kind in ['note', 'canvas', 'paper', 'flashcards', 'board', 'folder'])
          _key('home-new-$kind'),
      ];
      final sizes = {for (final tile in tiles) tester.getSize(tile)};
      expect(sizes, hasLength(1));
      for (final tile in tiles) {
        expect(
          find.descendant(of: tile, matching: find.byType(CustomPaint)),
          findsWidgets,
          reason: 'a sketch of what it makes',
        );
      }
      expect(find.descendant(of: home, matching: find.bySemanticsLabel('New Canvas')), findsOneWidget);
      // A recent note: its title, its folder, when it changed.
      final row = _key('home-file-Projects/Budget.md');
      expect(find.descendant(of: row, matching: find.text('Projects')), findsOneWidget);
      final when = RegExp(r'just now|ago|yesterday|last ');
      expect(
        find.descendant(
          of: row,
          matching: find.byWidgetPredicate((w) => w is Text && when.hasMatch(w.data ?? '')),
        ),
        findsOneWidget,
      );
      final status = find.descendant(of: home, matching: _key('vault-status'));
      expect(tester.getTopLeft(status).dy, greaterThan(tester.getTopLeft(find.text('Recent')).dy));
      expect(find.descendant(of: status, matching: find.textContaining(' notes')), findsOneWidget);
      await closeApp(tester);
    },
  );

  testWidgets('Home on a phone: + opens a menu of what it makes, each on the screen, over the button', (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(393, 852));
    tabsOf(tester).goHome();
    await tester.pumpAndSettle();
    expect(_key('home-new-note'), findsNothing);
    expectHittable(tester, _key('home-new'));
    await tester.tap(_key('home-new'));
    await tester.pumpAndSettle();
    for (final key in ['menu-add-files', 'menu-add-photos']) {
      expect(_key(key), findsOneWidget, reason: 'a phone’s Files has no + for them');
    }
    final button = tester.getRect(_key('home-new'));
    for (final kind in ['note', 'canvas', 'paper', 'flashcards', 'board', 'folder']) {
      final row = _key('home-new-$kind');
      expectOnScreen(tester, row, reason: kind);
      expect(tester.getRect(row).bottom, lessThanOrEqualTo(button.top), reason: 'over the button');
    }
    // A tap on the page only closes it.
    await tester.tapAt(const Offset(40, 200));
    await tester.pumpAndSettle();
    expect(_key('home-new-note'), findsNothing);
    expect(_key('home-page'), findsOneWidget);
    await newFromHome(tester, 'folder');
    expect(find.byKey(const Key('rename-dialog')), findsOneWidget, reason: 'New Folder asks its name');
    expect(tester.takeException(), isNull, reason: 'no overflow');
    await closeApp(tester);
  });

  testWidgets('Home in a read-only vault has no New tiles', (tester) async {
    const picked = VaultRecord(id: 'a', kind: VaultKind.folder, name: 'Picked', bookmark: 'bm');
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      MemoryVaultRegistryStore(const VaultList([picked], 'a')),
      size: treeWindow,
    );
    expect(_key('home-new-note'), findsNothing);
    expect(_key('home-file-Ideas.md'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a phone in a read-only vault: search over Recent, no +', (tester) async {
    const picked = VaultRecord(id: 'a', kind: VaultKind.folder, name: 'Picked', bookmark: 'bm');
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      MemoryVaultRegistryStore(const VaultList([picked], 'a')),
      size: const Size(393, 852),
    );
    expect(_key('home-new'), findsNothing);
    expectHittable(tester, _key('home-search'));
    await closeApp(tester);
  });

  testWidgets('a phone’s Home: no Pinned until a file is pinned, its sections on the page’s edges', (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(393, 852));
    tabsOf(tester).goHome();
    await tester.pumpAndSettle();
    expect(find.text('Pinned'), findsNothing);
    final edge = tester.getTopLeft(find.text('Recent')).dx;
    expect(tester.getTopLeft(find.text('Files', skipOffstage: false)).dx, moreOrLessEquals(edge));
    await containerOf(tester).read(pinsProvider.notifier).toggle(VaultPath('Ideas.md'));
    await tester.pumpAndSettle();
    expect(find.text('Pinned', skipOffstage: false), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('pins that can’t be saved: said once, kept, written with the next change', (tester) async {
    final host = await hostWith(notes);
    await pumpNoteDuo(tester, host, alphaOpen());
    final pins = containerOf(tester).read(pinsProvider.notifier);
    await containerOf(tester).read(pinsProvider.future);
    host.refuses = (path) => path.endsWith(BookmarkList.fileName) || path.contains('bookmarks');
    await pins.toggle(VaultPath('Ideas.md'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t save the pins: the disk is full'), findsOneWidget);
    final said = containerOf(tester).read(saveProblemsProvider);
    await pins.toggle(VaultPath('Archive/Old.md'));
    await tester.pumpAndSettle();
    expect(containerOf(tester).read(saveProblemsProvider), same(said), reason: 'the same problem');
    host.refuses = (_) => false;
    await sessionOf(tester).saveAll();
    expect(await _pinned(tester), ['Ideas.md', 'Archive/Old.md']);
    await closeApp(tester);
  });

  test('a card’s times are a word or two', () {
    final now = DateTime(2026, 11, 23, 12);
    String at(Duration ago) => shortRelativeTime(now.subtract(ago), now);
    expect(at(const Duration(seconds: 20)), 'now');
    expect(at(const Duration(seconds: -20)), 'now', reason: 'a clock ahead');
    expect(at(const Duration(minutes: 10)), '10 min');
    expect(at(const Duration(hours: 1)), '1 hour');
    expect(at(const Duration(hours: 23)), '23 hours');
    expect(at(const Duration(hours: 25)), 'Yesterday');
    expect(at(const Duration(days: 4)), '4 days');
    expect(at(const Duration(days: 15)), '2 weeks');
    expect(at(const Duration(days: 95)), '3 months');
    expect(at(const Duration(days: 370)), '1 year');
  });

  test('relative times read as a person says them', () {
    final now = DateTime(2026, 11, 23, 12);
    String at(Duration ago) => relativeTime(now.subtract(ago), now);
    expect(at(const Duration(seconds: 20)), 'just now');
    expect(relativeTime(now.add(const Duration(minutes: 5)), now), 'just now');
    expect(at(const Duration(minutes: 1)), '1 minute ago');
    expect(at(const Duration(minutes: 45)), '45 minutes ago');
    expect(at(const Duration(hours: 3)), '3 hours ago');
    expect(at(const Duration(hours: 30)), 'yesterday');
    expect(at(const Duration(days: 4)), '4 days ago');
    expect(at(const Duration(days: 8)), 'last week');
    expect(at(const Duration(days: 20)), '2 weeks ago');
    expect(relativeTime(DateTime(2026, 9, 1), now), '2 months ago');
    expect(relativeTime(DateTime(2025, 10, 1), now), 'last year');
    expect(relativeTime(DateTime(2023, 1, 1), now), '3 years ago');
  });
}
