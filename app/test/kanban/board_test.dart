// Kanban boards: a note marked `kanban-plugin: board` opens on its lanes, not its text; cards
// are added, edited, dragged and moved as edits of the note, in the Kanban plugin's layout;
// lanes are added, renamed, moved and deleted; New Kanban Board makes one; a board has its own
// icon.
import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/editor.dart';
import 'package:obsidian_md/obsidian_md.dart' show newKanbanBoard;
import 'package:vault/vault.dart';

import '../layout_rules.dart';
import '../shell/support.dart';

const _board = '''---

kanban-plugin: board

---

## To Do

- [ ] Write the spec
- [ ] Draw the lanes


## Doing

- [ ] Parse the board


## Done

**Complete**
- [x] Read the plugin


''';

Future<String> _file(WidgetTester tester, String path) => sessionOf(tester).vault.readText(VaultPath(path));

String? _open(WidgetTester tester) => sessionOf(tester).documents.openText(VaultPath('Plan.md'));

Future<void> _openBoard(WidgetTester tester) async {
  await pumpNoteDuo(tester, await hostWith({'Plan.md': _board}), alphaOpen(), size: const Size(1200, 800));
  tabsOf(tester).open(note('Plan.md'));
  await tester.pumpAndSettle();
}

Finder _card(int lane, int index) => find.byKey(ValueKey('board-card-$lane-$index'));

/// [finder] scrolled into view first: the lanes scroll sideways.
Future<Finder> _shown(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  return finder;
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.tap(await _shown(tester, find.byKey(Key(key))));
  await tester.pumpAndSettle();
}

/// A hold on the card that doesn't move: its menu, then [item].
Future<void> _cardMenu(WidgetTester tester, int lane, int index, String item) async {
  await tester.longPress(await _shown(tester, _card(lane, index)));
  await tester.pumpAndSettle();
  await _tapKey(tester, item);
}

Future<void> _laneMenu(WidgetTester tester, int lane, String item) async {
  await tester.tap(await _shown(tester, find.byKey(ValueKey('board-lane-menu-$lane'))));
  await tester.pumpAndSettle();
  await _tapKey(tester, item);
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('board-text')), text);
  await tester.pump(); // Save turns on
  await _tapKey(tester, 'board-save');
}

void main() {
  testWidgets('a board opens on its lanes; the mode menu shows its text, and its lanes again', (
    tester,
  ) async {
    await _openBoard(tester);
    expect(find.byKey(const Key('board-page')), findsOneWidget);
    expect(find.byType(NoteEditor), findsNothing);
    expect(tester.widget<Text>(find.byKey(const Key('board-count'))).data, '3 lanes · 4 cards');
    for (final title in ['To Do', 'Doing', 'Done']) {
      expect(
        find.descendant(of: find.byKey(const Key('board-page')), matching: find.text(title)),
        findsOneWidget,
        reason: 'a lane (the outline has its heading too)',
      );
    }
    expect(tester.widget<Text>(find.byKey(const ValueKey('board-lane-count-0'))).data, '2');
    expect(find.textContaining('Write the spec'), findsOneWidget);

    await tester.tap(find.byKey(const Key('note-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('note-mode-livePreview')));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditor), findsOneWidget);
    await tester.tap(find.byKey(const Key('note-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('note-mode-board')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('board-page')), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('cards are added, edited, checked, archived and deleted as edits of the note', (tester) async {
    await _openBoard(tester);
    await _tapKey(tester, 'board-add-card-1');
    await _type(tester, 'Write the parser\nwith tests');
    expect(
      _open(tester),
      contains('- [ ] Parse the board\n- [ ] Write the parser\n    with tests\n\n\n## Done'),
    );

    await tester.tap(await _shown(tester, _card(0, 1)));
    await tester.pumpAndSettle();
    expect(find.text('Edit Card'), findsOneWidget);
    await _type(tester, 'Draw the lanes side by side');
    expect(_open(tester), contains('- [ ] Draw the lanes side by side\n\n\n## Doing'));

    await _cardMenu(tester, 0, 0, 'board-card-check');
    expect(_open(tester), contains('- [x] Write the spec\n'));
    await _cardMenu(tester, 2, 0, 'board-card-archive');
    expect(_open(tester), endsWith('**Complete**\n\n\n***\n\n## Archive\n\n- [x] Read the plugin\n'));
    await _cardMenu(tester, 1, 1, 'board-card-delete');
    expect(_open(tester), isNot(contains('Write the parser')));
    expect(tester.widget<Text>(find.byKey(const Key('board-count'))).data, '3 lanes · 3 cards');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(await _file(tester, 'Plan.md'), _open(tester), reason: 'saved');
    await closeApp(tester);
  });

  testWidgets("a lane's name opens its menu under it; its + adds a card before the others", (tester) async {
    await _openBoard(tester);
    final name = find.byKey(const ValueKey('board-lane-menu-0'));
    await tester.tap(find.descendant(of: name, matching: find.text('To Do')));
    await tester.pumpAndSettle();
    final item = tester.getRect(find.byKey(const Key('board-lane-rename')));
    final lane = tester.getRect(find.byKey(const ValueKey('board-lane-0')));
    expect(item.top, lessThan(lane.bottom), reason: 'by the name, not under the lane');
    await tester.tapAt(const Offset(600, 700));
    await tester.pumpAndSettle();

    await _tapKey(tester, 'board-add-first-0');
    await _type(tester, 'Read the plugin first');
    expect(_open(tester), contains('## To Do\n\n- [ ] Read the plugin first\n- [ ] Write the spec\n'));
    await closeApp(tester);
  });

  testWidgets('a card dragged into Done is checked; Move To takes one back, open again', (tester) async {
    await _openBoard(tester);
    final gesture = await tester.startGesture(tester.getCenter(_card(0, 0)));
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(20, 10));
    await tester.pump();
    await gesture.moveTo(tester.getCenter(find.byKey(const ValueKey('board-add-card-2'))));
    await tester.pump();
    await gesture.moveBy(const Offset(0, -2));
    await tester.pump();
    expect(find.byKey(const Key('board-drop-place')), findsOneWidget, reason: 'where it would go');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(_open(tester), contains('## To Do\n\n- [ ] Draw the lanes\n\n\n## Doing'));
    expect(_open(tester), contains('- [x] Read the plugin\n- [x] Write the spec\n\n\n'));

    await _cardMenu(tester, 2, 1, 'board-card-move-0');
    expect(_open(tester), contains('## To Do\n\n- [ ] Draw the lanes\n- [ ] Write the spec\n\n\n## Doing'));
    await closeApp(tester);
  });

  testWidgets('a card let go at the edge: the lanes stop scrolling', (tester) async {
    await pumpNoteDuo(tester, await hostWith({'Plan.md': _board}), alphaOpen(), size: const Size(393, 852));
    tabsOf(tester).open(note('Plan.md'));
    await tester.pumpAndSettle();
    final from = tester.getCenter(_card(0, 0));
    double left() =>
        tester.getRect(find.byKey(const ValueKey('board-lane-menu-0'), skipOffstage: false)).left;
    final start = left();
    final gesture = await tester.startGesture(from);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await gesture.moveTo(Offset(388, from.dy));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(left(), lessThan(start), reason: 'held at the edge, they scroll');
    await gesture.up();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final stopped = left();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(left(), stopped);
    await tester.pumpAndSettle();
  });

  testWidgets('lanes are added, renamed, moved and deleted (asked first when it has cards)', (tester) async {
    await _openBoard(tester);
    await _tapKey(tester, 'board-add-lane');
    await _type(tester, 'Later');
    expect(_open(tester), endsWith('- [x] Read the plugin\n\n\n## Later\n\n\n\n'));

    await _laneMenu(tester, 1, 'board-lane-rename');
    await _type(tester, 'In Progress');
    expect(_open(tester), contains('\n## In Progress\n\n- [ ] Parse the board\n'));

    await _laneMenu(tester, 0, 'board-lane-right');
    expect(_open(tester), contains('## In Progress\n\n- [ ] Parse the board\n\n\n## To Do\n'));

    await _laneMenu(tester, 3, 'board-lane-delete');
    expect(find.byKey(const Key('board-lane-delete-dialog')), findsNothing, reason: 'no cards: no question');
    expect(_open(tester), isNot(contains('Later')));
    await _laneMenu(tester, 0, 'board-lane-delete');
    expect(find.byKey(const Key('board-lane-delete-dialog')), findsOneWidget);
    await _tapKey(tester, 'board-lane-delete-confirm');
    expect(_open(tester), isNot(contains('Parse the board')));
    expect(tester.widget<Text>(find.byKey(const Key('board-count'))).data, '2 lanes · 3 cards');
    await closeApp(tester);
  });

  testWidgets("New Kanban Board makes the plugin's board and opens its lanes; its tab has its icon", (
    tester,
  ) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Plain.md': 'Words.\n'}),
      alphaOpen(),
      size: const Size(1200, 800),
    );
    await tester.tap(find.byKey(const Key('files-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menu-new-board')));
    await tester.pumpAndSettle();
    expect(await _file(tester, 'Kanban.md'), newKanbanBoard);
    expect(find.byKey(const Key('board-page')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('board-count'))).data, '3 lanes · 0 cards');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byIcon(AppIcons.kanban), findsWidgets, reason: 'the tab, once indexed');
    await closeApp(tester);
  });

  testWidgets('on a phone Add Lane is in the toolbar, Add Card at each lane’s end', (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith({'Plan.md': _board}), alphaOpen());
    tabsOf(tester).open(note('Plan.md'));
    await tester.pumpAndSettle();
    final bar = find.byKey(const Key('page-toolbar'));
    expectAtBottom(tester, bar, inset: 34);
    expect(find.descendant(of: bar, matching: find.byKey(const Key('board-add-lane'))), findsOneWidget);
    expect(find.descendant(of: bar, matching: find.byKey(const Key('board-add-card'))), findsNothing);
    expectClear(tester, find.byKey(const ValueKey(('lane', 0))), bar, reason: 'the lanes end above the bar');

    await tester.tap(find.byKey(const ValueKey('board-add-card-0')));
    await tester.pumpAndSettle();
    await _type(tester, 'Plan the toolbar');
    expect(_open(tester), contains('- [ ] Draw the lanes\n- [ ] Plan the toolbar\n\n\n## Doing'));

    await tester.tap(find.byKey(const Key('board-add-lane')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('board-lane-dialog')), findsOneWidget);
    await closeApp(tester);
  });
}
