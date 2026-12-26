// The folder scrolled into keeps its row at the top of the tree,
// in the sidebar and on a phone's Home: which row, pushed by the next one, its tap, its
// menu and a drop on it.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/library/stuck_folders.dart';
import 'package:note_duo/features/library/tree_rows.dart';
import 'package:vault/vault.dart';

import '../../shell/support.dart';

Finder _row(String path) => find.byKey(ValueKey('sidebar-file-$path'));
Finder _stuck(String path) => find.byKey(ValueKey('sidebar-stuck-$path'));

void main() {
  group('which rows', () {
    // 0 a, 1 a/b, 2 a/b/x, 3 a/b/y, 4 a/1, 5 a/2, 6 c, 7 c/1, 8 d: 10 tall each.
    final tree = RowTree([1, 2, 3, 3, 2, 2, 1, 2, 1]);
    final rows = RowOffsets(List.filled(9, 10));
    List<StuckRow> at(double line) => stuckFolders(tree, rows, line, 10);

    test('what is inside what', () {
      expect(tree.parent, [-1, 0, 1, 1, 0, 0, -1, 6, -1]);
      expect(tree.after, [6, 4, 3, 4, 5, 6, 8, 8, 9]);
    });

    test('the innermost folder the line is in; none over its own row, at the top level or outside', () {
      expect(at(-5), isEmpty);
      expect(at(0), isEmpty);
      expect(at(10), isEmpty, reason: 'a/b’s own row is there');
      expect(at(15), [(row: 1, top: 15.0)]);
      expect(at(45), [(row: 0, top: 45.0)]);
      expect(at(85), isEmpty);
      expect(at(90), isEmpty);
    });

    test('the next open folder pushes it; its own end uncovers the folder around it', () {
      expect(at(4), [(row: 0, top: 0.0)], reason: 'a/b comes at 10');
      expect(at(34), [(row: 0, top: 34.0), (row: 1, top: 30.0)], reason: 'a/b ends at 40, in a');
      expect(at(55), [(row: 0, top: 50.0)], reason: 'c comes at 60, a ends there');
      expect(at(75), [(row: 6, top: 70.0)], reason: 'nothing around c');
    });

    test('rows with no room are passed over', () {
      final closing = RowOffsets([10, 0, 0, 0, 10, 10, 10, 10, 10]);
      expect(stuckFolders(tree, closing, 15, 10), [(row: 0, top: 15.0)]);
      expect(closing.rowAt(10), 4);
      expect(closing.rowReaching(10), 0);
      expect(RowOffsets(const []).rowAt(5), 0);
    });
  });

  final notes = {
    for (var i = 10; i < 50; i++) 'Daily/Day $i.md': '# Day $i',
    for (var i = 10; i < 50; i++) 'Daily/Old/Past $i.md': '# Past $i',
    for (var i = 10; i < 50; i++) 'Zoo $i.md': '# Zoo $i',
    'Inbox/Later.md': '# Later',
  };

  ScrollPosition position(WidgetTester tester, String list) => tester
      .state<ScrollableState>(
        find.descendant(of: find.byKey(Key(list)), matching: find.byType(Scrollable)).first,
      )
      .position;

  Future<void> press(WidgetTester tester, Finder row) async {
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  testWidgets('the sidebar: nested folders take turns, a tap closes one where its row is', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: treeWindow);
    final list = position(tester, 'sidebar-list');
    final top = tester.getRect(find.byKey(const Key('sidebar-list'))).top;
    await press(tester, _row('Daily'));
    expect(find.byKey(const Key('stuck-folder')), findsNothing);
    await press(tester, _row('Daily/Old'));

    Future<void> under(Finder row) async {
      // Its top edge a little over the list's.
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find
            .descendant(of: find.byKey(const Key('sidebar-list')), matching: find.byType(Scrollable))
            .first,
      );
      await tester.pumpAndSettle();
      list.jumpTo(list.pixels + tester.getRect(row).top - top + 5);
      await tester.pump();
    }

    await under(_row('Daily/Old/Past 30.md'));
    expect(_stuck('Daily/Old').hitTestable(), findsOneWidget);
    expect(_stuck('Daily'), findsNothing);
    await under(_row('Daily/Day 30.md'));
    expect(_stuck('Daily').hitTestable(), findsOneWidget);
    expect(_stuck('Daily/Old'), findsNothing);

    // Closed: its own row is where the kept one was.
    final at = tester.getRect(_stuck('Daily'));
    await press(tester, _stuck('Daily'));
    expect(_stuck('Daily'), findsNothing);
    expect(_row('Daily/Day 30.md'), findsNothing);
    expect(tester.getRect(_row('Daily').hitTestable()).top, moreOrLessEquals(at.top, epsilon: 1));
    // Past every folder: none.
    await under(_row('Zoo 20.md'));
    expect(find.byKey(const Key('stuck-folder')), findsNothing);
    await closeApp(tester);
  });

  testWidgets('its menu opens and a note is dropped into it', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: treeWindow);
    final list = position(tester, 'sidebar-list');
    await press(tester, _row('Daily'));
    final top = tester.getRect(find.byKey(const Key('sidebar-list'))).top;
    // To the end of Daily, its last notes and the ones after it on screen.
    await tester.scrollUntilVisible(
      _row('Zoo 12.md'),
      200,
      scrollable: find
          .descendant(of: find.byKey(const Key('sidebar-list')), matching: find.byType(Scrollable))
          .first,
    );
    await tester.pumpAndSettle();
    list.jumpTo(list.pixels - 400);
    await tester.pumpAndSettle();
    expect(tester.getRect(_stuck('Daily')).top, moreOrLessEquals(top, epsilon: 6));

    await tester.longPress(_stuck('Daily'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('menu-folder-look')), findsOneWidget);
    await tester.tapAt(const Offset(700, 1190));
    await tester.pumpAndSettle();
    final at = list.pixels;

    final hand = await tester.startGesture(tester.getCenter(_row('Zoo 11.md')));
    await tester.pump(const Duration(milliseconds: 700));
    await hand.moveBy(const Offset(0, -30));
    await tester.pump();
    await hand.moveTo(tester.getCenter(_stuck('Daily')));
    await tester.pump();
    await hand.up();
    await tester.pumpAndSettle();
    final moved = await sessionOf(tester).vault.items(VaultPath('Daily'));
    expect(moved.map((i) => i.path.name), contains('Zoo 11.md'));
    expect(list.pixels, at, reason: 'the list stays where it was');
    await closeApp(tester);
  });

  testWidgets('a phone’s Home: under the search field; a tap closes the folder', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(390, 844));
    final dpr = tester.view.devicePixelRatio;
    tester.view.padding = FakeViewPadding(top: 47 * dpr, bottom: 34 * dpr);
    tester.view.viewPadding = tester.view.padding;
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    await tester.pumpAndSettle();
    final home = find
        .descendant(of: find.byKey(const Key('home-page')), matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(_row('Daily'), 200, scrollable: home);
    await tester.pumpAndSettle();
    await press(tester, _row('Daily'));
    await tester.scrollUntilVisible(_row('Daily/Day 30.md'), 200, scrollable: home);
    await tester.pumpAndSettle();

    final search = tester.getRect(find.byKey(const Key('home-search')));
    final stuck = tester.getRect(_stuck('Daily').hitTestable());
    expect(
      stuck.top,
      inInclusiveRange(search.bottom, search.bottom + 16),
      reason: 'right under the search field',
    );
    final band = tester.getRect(find.byKey(const Key('stuck-folder')));
    expect(band.left, inExclusiveRange(0, stuck.left + 1), reason: 'as wide as its group');
    expect(band.right, inExclusiveRange(stuck.right - 1, 390));
    final before = position(tester, 'home-page').pixels;
    await press(tester, _stuck('Daily'));
    expect(position(tester, 'home-page').pixels, lessThan(before));
    expect(tester.getRect(_row('Daily').hitTestable()).top, greaterThanOrEqualTo(search.bottom));
    await closeApp(tester);
  });
}
