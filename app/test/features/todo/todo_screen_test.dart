// The To-do screen: To-do.md's lists in the sidebar, Upcoming by day, a list on its own; ticks, quick entry,
// the editor and the lists' menu all edit the note's open document. Mock files.
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/todo/todo_view.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/workspace_screen.dart';
import 'package:planner/planner.dart';

import '../../shell/support.dart';

const _todo = '''## Inbox

- [ ] Call the bank 📅 2026-11-27
- [ ] Pick up the parcel ⏫ 📅 2026-11-30
- [ ] Book the dentist

## Home

- [ ] Fix the tap 📅 2026-12-02
- [x] Take out the recycling ✅ 2026-11-28
''';

final _now = DateTime(2026, 11, 29, 10); // a Sunday

ProviderContainer _c(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(WorkspaceScreen, skipOffstage: false)));

String _text(WidgetTester tester) => _c(tester).read(todoFileProvider)!.text;

Future<MemoryPreferencesStore> _pump(
  WidgetTester tester, {
  Map<String, String> files = const {todoPath: _todo},
  Size size = const Size(1200, 800),
  Map<String, Object?> preferences = const {},
}) async {
  final store = MemoryPreferencesStore({'screen': 'todo', ...preferences});
  await pumpNoteDuo(
    tester,
    await hostWith({'Plan.md': '# Plan', ...files}),
    alphaOpen(),
    size: size,
    preferences: store,
    overrides: [clockProvider.overrideWithValue(() => _now)],
  );
  return store;
}

Finder _field(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(EditableText));

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(_field(key), text);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

/// The header's title: the list on show.
String _title() {
  final title = find.descendant(of: find.byKey(const Key('screen-title')), matching: find.byType(Text));
  return (title.evaluate().first.widget as Text).data!;
}

/// One of the editor's rows' menu, a choice of it picked.
Future<void> _choose(WidgetTester tester, String row, String choice) async {
  for (final key in [row, '$row-$choice']) {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }
}

Finder _inPage(Finder f) => find.descendant(of: find.byKey(const Key('todo-screen')), matching: f);

void main() {
  testWidgets('Upcoming by day beside the lists; a list picked shows on its own and is kept', (tester) async {
    final store = await _pump(tester);
    expect(_title(), 'Upcoming');
    final groups = [
      for (final e in find.byWidgetPredicate((w) => w.key is ValueKey<String>).evaluate())
        if ((e.widget.key! as ValueKey<String>).value case final k when k.startsWith('group-'))
          k.substring(6),
    ];
    expect(groups, ['Late', 'Tomorrow', 'Wednesday', 'No Date']);
    expect(find.byKey(const Key('done-count')), findsOneWidget, reason: '1 done, folded');
    // The lists are the sidebar's (beside), not the page's.
    expect(
      find.descendant(of: find.byKey(const Key('todo-side')), matching: find.text('Inbox')),
      findsOneWidget,
    );
    expect(_inPage(find.byKey(const Key('my-lists'))), findsNothing);

    await tester.tap(
      find.descendant(of: find.byKey(const Key('side-list-Home')), matching: find.text('Home')),
    );
    await tester.pumpAndSettle();
    expect(_title(), 'Home');
    expect(_inPage(find.byKey(const Key('todo-Fix the tap'))), findsOneWidget);
    expect(_inPage(find.byKey(const Key('todo-Call the bank'))), findsNothing);
    expect(store.saved?['planner.todoView'], 'Home');
  });

  testWidgets('a tick edits To-do.md; Show Done shows the done ones', (tester) async {
    final store = await _pump(tester);
    await tester.tap(find.byKey(const Key('check-Call the bank')));
    await tester.pumpAndSettle();
    expect(_text(tester), contains('- [x] Call the bank 📅 2026-11-27 ✅ 2026-11-29\n'));
    expect(find.text('Show 2 done'), findsOneWidget);
    await tester.tap(find.byKey(const Key('done-count')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('group-Done')), findsOneWidget);
    expect(find.byKey(const Key('todo-Take out the recycling')), findsOneWidget);
    expect(store.saved?['planner.showDone'], isTrue);
  });

  testWidgets('quick entry: what it understood shows; Return adds to the list shown', (tester) async {
    await _pump(tester, preferences: {'todoView': 'Home'});
    await tester.enterText(_field('quick-add-Home'), 'Paint the door tomorrow !');
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const Key('quick-add-heard'))).data,
      '“Paint the door” · Tomorrow · Flagged',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      _text(tester),
      contains(
        '- [ ] Fix the tap 📅 2026-12-02\n- [x] Take out the recycling ✅ 2026-11-28\n- [ ] Paint the door ⏫ 📅 2026-11-30\n',
      ),
    );
    expect(_inPage(find.byKey(const Key('todo-Paint the door'))), findsOneWidget);
  });

  testWidgets('the editor: its day, its list, its flag, its words and notes, Delete', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('todo-Book the dentist')));
    await tester.pumpAndSettle();
    await _choose(tester, 'due', 'Tomorrow');
    expect(_text(tester), contains('- [ ] Book the dentist 📅 2026-11-30\n'));
    await _choose(tester, 'flag', 'flagged');
    expect(_text(tester), contains('- [ ] Book the dentist 📅 2026-11-30 ⏫\n'));
    await _choose(tester, 'list', 'Home');
    expect(_text(tester), endsWith('- [ ] Book the dentist 📅 2026-11-30 ⏫\n'), reason: "at Home's end");
    await _type(tester, 'todo-title', 'Book the hygienist');
    expect(_text(tester), contains('- [ ] Book the hygienist 📅 2026-11-30 ⏫'));
    await tester.enterText(_field('todo-notes'), 'Ask for a morning');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('todo-delete'))); // the panel scrolls to it
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('todo-delete')));
    await tester.pumpAndSettle();
    expect(_text(tester), isNot(contains('hygienist')));
  });

  testWidgets('the editor: Remind Me on the morning of its day, Urgent; both in the line and the row', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('todo-Call the bank')));
    await tester.pumpAndSettle();
    Future<void> tap(String key) async {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    expect(find.byKey(const Key('remind-time')), findsNothing);
    await _choose(tester, 'due', 'Tomorrow');
    await tap('todo-remind');
    expect(_text(tester), contains('- [ ] Call the bank ⏰ 2026-11-30 09:00 📅 2026-11-30\n'));
    expect(find.byKey(const Key('remind-day')), findsOneWidget);
    expect(find.byKey(const Key('remind-time')), findsOneWidget);
    await _choose(tester, 'flag', 'urgent');
    expect(_text(tester), contains('- [ ] Call the bank ⏰ 2026-11-30 09:00 📅 2026-11-30 🔺\n'));
    await tap('todo-remind');
    await _choose(tester, 'flag', 'none');
    expect(_text(tester), contains('- [ ] Call the bank 📅 2026-11-30\n'));
  });

  testWidgets('notes typed are written when the editor closes', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('todo-Book the dentist')));
    await tester.pumpAndSettle();
    await tester.enterText(_field('todo-notes'), 'Ask for a morning');
    await tester.enterText(_field('todo-title'), 'Book the hygienist');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_text(tester), contains('- [ ] Book the hygienist\n    Ask for a morning\n'));
  });

  testWidgets('a link and a place, written under it as the calendar wrote them (internal 1164)', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('todo-Book the dentist')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('todo-link')));
    await tester.pumpAndSettle();
    await _type(tester, 'todo-link', 'dentist.example');
    expect(_text(tester), contains('- [ ] Book the dentist\n    https://dentist.example\n'));
    await tester.tap(find.byKey(const Key('todo-place')));
    await tester.pumpAndSettle();
    await tester.enterText(_field('todo-place'), 'Mill Street 1');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      _text(tester),
      contains('- [ ] Book the dentist\n    📍 Mill Street 1\n    https://dentist.example\n'),
    );
    expect(_inPage(find.text('dentist.example')), findsOneWidget, reason: 'its row shows the link');
    expect(_inPage(find.text('Mill Street 1')), findsOneWidget, reason: 'and the place');
  });

  testWidgets("a list's menu renames it (the view follows) and deletes it after asking", (tester) async {
    await _pump(tester, preferences: {'todoView': 'Home'});
    final row = find.descendant(of: find.byKey(const Key('side-list-Home')), matching: find.text('Home'));
    await tester.tapAt(tester.getCenter(row), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rename-list')));
    await tester.pumpAndSettle();
    await _type(tester, 'name-field', 'House');
    expect(_text(tester), contains('## House\n'));
    expect(_title(), 'House');

    final house = find.descendant(of: find.byKey(const Key('side-list-House')), matching: find.text('House'));
    await tester.tapAt(tester.getCenter(house), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-list')));
    await tester.pumpAndSettle();
    expect(find.text('Deletes the list and its 2 to-dos from To-do.md.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('delete-list-confirm')));
    await tester.pumpAndSettle();
    expect(_text(tester), isNot(contains('House')));
    expect(_title(), 'Upcoming');
  });

  testWidgets('a vault without To-do.md: no lists yet; the first to-do makes the note', (tester) async {
    await _pump(tester, files: const {});
    expect(find.text('No lists'), findsOneWidget);
    expect(find.byKey(const Key('upcoming-empty')), findsOneWidget);
    await _type(tester, 'quick-add-upcoming', 'Buy milk');
    await tester.pumpAndSettle();
    expect(await sessionOf(tester).vault.readText(todoNotePath), '## Inbox\n\n- [ ] Buy milk\n');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('todo-Buy milk')), findsOneWidget);
  });

  testWidgets('the sidebar hidden: the lists come into the page, on its left', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('toggle-sidebar')));
    await tester.pumpAndSettle();
    expect(_inPage(find.byKey(const Key('my-lists'))), findsOneWidget);
    await tester.tap(
      _inPage(find.descendant(of: find.byKey(const Key('side-list-Home')), matching: find.text('Home'))),
    );
    await tester.pumpAndSettle();
    expect(_title(), 'Home');
  });

  testWidgets('a narrow page beside the sidebar has the to-dos only, a tap opens the panel', (tester) async {
    await _pump(tester, size: const Size(834, 1100));
    expect(find.byKey(const Key('todo-side')), findsOneWidget);
    expect(_inPage(find.byKey(const Key('my-lists'))), findsNothing);
    expect(find.byKey(const Key('todo-chips')), findsNothing);
    await tester.tap(find.byKey(const Key('todo-Book the dentist')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('todo-details')), findsNothing);
    expect(find.byKey(const Key('todo-title')), findsOneWidget);
  });

  testWidgets("a day's to-dos leave the day to the heading, a late one says it", (tester) async {
    await _pump(tester);
    Finder due(String title) =>
        find.descendant(of: find.byKey(Key('todo-$title')), matching: find.byType(DueLabel));
    expect(due('Call the bank'), findsOneWidget);
    expect(due('Pick up the parcel'), findsNothing);
    _c(tester).read(todoViewProvider.notifier).show('Home');
    await tester.pumpAndSettle();
    expect(due('Fix the tap'), findsOneWidget, reason: 'a list has no days for headings');
  });

  testWidgets("the box and the flag are level with the words' first line, at any text size", (tester) async {
    for (final scale in [1.0, 2.0]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(
        tester,
        files: {todoPath: '## Inbox\n\n- [ ] ${'Many words ' * 20}⏫\n'},
        size: const Size(393, 852),
      );
      final title = ('Many words ' * 20).trim();
      final words = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text(title), matching: find.byType(RichText)),
      );
      final line = words.getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 4)).first;
      final middle = words.localToGlobal(line.toRect().center).dy;
      for (final key in ['check-$title', 'flag-of-$title']) {
        expect(tester.getCenter(find.byKey(Key(key))).dy, closeTo(middle, 2), reason: '$key at $scale');
      }
      await closeApp(tester);
    }
  });
}
