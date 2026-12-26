// The sidebar's tree follows the page: a note opened anywhere opens its folders and shows its
// row; it never fights the user: a click in the tree doesn't scroll it, a folder closed stays
// closed, a list scrolled away stays there.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/features/library/library.dart';
import 'package:note_duo/shell/workspace_screen.dart';
import 'package:vault/vault.dart';

import '../../shell/support.dart';

Finder _row(String path) => find.byKey(ValueKey('sidebar-file-$path'));

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(WorkspaceScreen)));

ScrollPosition _list(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(of: find.byKey(const Key('sidebar-list')), matching: find.byType(Scrollable)).first,
    )
    .position;

void main() {
  final notes = {
    for (var i = 10; i < 60; i++) 'Daily/Day $i.md': '# Day $i',
    'Work/Deep/Plan.md': '# Plan',
    'Ideas.md': '# Ideas',
  };

  Future<void> open(WidgetTester tester, String path) async {
    tabsOf(tester).open(note(path));
    await tester.pumpAndSettle();
  }

  testWidgets('a note opened elsewhere: its folders open, its row comes into view, marked', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: treeWindow);
    await open(tester, 'Daily/Day 50.md');
    expect(_row('Daily/Day 50.md').hitTestable(), findsOneWidget);
    expect(tester.widget<FSidebarItem>(_row('Daily/Day 50.md')).selected, isTrue);
    await open(tester, 'Work/Deep/Plan.md');
    expect(_row('Work/Deep/Plan.md').hitTestable(), findsOneWidget, reason: 'folders in folders');
    // One already in view: the list stays.
    final at = _list(tester).pixels;
    await open(tester, 'Ideas.md');
    expect(_list(tester).pixels, at);
    await closeApp(tester);
  });

  testWidgets('a click in the tree doesn’t scroll it, a list scrolled away stays there', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: treeWindow);
    await open(tester, 'Daily/Day 30.md');
    // A row cut by the list's top edge.
    final list = _list(tester), top = tester.getRect(find.byKey(const Key('sidebar-list'))).top;
    list.jumpTo(list.pixels + tester.getRect(_row('Daily/Day 30.md')).bottom - top - 12);
    await tester.pump();
    final at = list.pixels;
    await tester.tapAt(Offset(tester.getCenter(_row('Daily/Day 30.md')).dx, top + 90));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).activeTab.destination, isNot(note('Daily/Day 30.md')));
    expect(list.pixels, at);
    list.jumpTo(0);
    await tester.pumpAndSettle();
    expect(list.pixels, 0);
    await closeApp(tester);
  });

  testWidgets('a folder closed over the open note stays closed, renamed too', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: treeWindow);
    await open(tester, 'Work/Deep/Plan.md');
    await tester.tap(_row('Work'));
    await tester.pumpAndSettle();
    expect(_row('Work/Deep/Plan.md'), findsNothing);
    await sessionOf(tester).vault.move(VaultPath('Work/Deep/Plan.md'), VaultPath('Work/Deep/Plans.md'));
    await tester.pumpAndSettle();
    expect(_container(tester).read(expandedFoldersProvider), {VaultPath('Work/Deep')});
    expect(_row('Work/Deep'), findsNothing);
    // Another page and back: it is opened again.
    await open(tester, 'Ideas.md');
    await open(tester, 'Work/Deep/Plans.md');
    expect(_row('Work/Deep/Plans.md').hitTestable(), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a phone’s Home is left as it was', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(390, 844));
    await open(tester, 'Daily/Day 50.md');
    expect(_container(tester).read(expandedFoldersProvider), isEmpty);
    await closeApp(tester);
  });
}
