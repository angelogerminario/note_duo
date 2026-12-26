// To-do's details beside its list, with room: a click picks a to-do, its editor shows at the right;
// another pick, the arrows, Space and Esc; nothing typed is lost. Mock files.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/todo/todo_pick.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/workspace_screen.dart';
import 'package:planner/planner.dart';

import '../../layout_rules.dart';
import '../../shell/support.dart';

const _todo = '''## Inbox

- [ ] One 📅 2026-11-29
- [ ] Two 📅 2026-11-30
- [ ] Three

## Home

- [ ] Four
''';

ProviderContainer _c(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(WorkspaceScreen, skipOffstage: false)));
String _text(WidgetTester tester) => _c(tester).read(todoFileProvider)!.text;
String? _picked(WidgetTester tester) => _c(tester).read(todoPickProvider)?.todo.title;
Finder _key(String key) => find.byKey(Key(key));
Finder _field(String key) => find.descendant(of: _key(key), matching: find.byType(EditableText));
String _typed(WidgetTester tester, String key) => tester.widget<EditableText>(_field(key)).controller.text;

/// `To-do.md` changed from outside the editor (its note, a sync).
void _change(WidgetTester tester, String from, String to) {
  final document = _c(tester).read(todoDocumentProvider).value!;
  applyText(document, document.doc.text.replaceFirst(from, to));
}

Future<void> _pump(WidgetTester tester, {Size size = const Size(1280, 800), String todo = _todo}) async {
  await pumpNoteDuo(
    tester,
    await hostWith({todoPath: todo}),
    alphaOpen(),
    size: size,
    preferences: MemoryPreferencesStore({'screen': 'todo'}),
    overrides: [clockProvider.overrideWithValue(() => DateTime(2026, 11, 29, 10))],
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a click opens the details beside the list, × closes them', (tester) async {
    await _pump(tester);
    expect(_key('todo-details'), findsNothing);
    await _tap(tester, 'todo-Two');
    expect(_typed(tester, 'todo-title'), 'Two');
    expectClear(tester, _key('todo-details'), _key('todo-Two'));
    expect(_key('todo-One').hitTestable(), findsOneWidget, reason: 'the list stays in view');
    await _tap(tester, 'todo-details-check');
    expect(_text(tester), contains('- [x] Two'));
    await _tap(tester, 'todo-details-close');
    expect(_key('todo-details'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('typed and another picked at once: written to the first, each field of it', (tester) async {
    await _pump(tester);
    await _tap(tester, 'todo-Two');
    await tester.enterText(_field('todo-title'), 'Second');
    await tester.enterText(_field('todo-notes'), 'Some notes');
    // Not by a tap (which leaves the field first): the pick alone.
    final file = _c(tester).read(todoFileProvider)!;
    _c(tester).read(todoPickProvider.notifier).pick(file.all.firstWhere((t) => t.title == 'Three'));
    await tester.pumpAndSettle();
    expect(_text(tester), contains('- [ ] Second 📅 2026-11-30\n    Some notes\n- [ ] Three\n'));
    expect(_typed(tester, 'todo-title'), 'Three');
    expect(_typed(tester, 'todo-notes'), '');

    await tester.enterText(_field('todo-notes'), 'More');
    await _tap(tester, 'todo-One');
    expect(_text(tester), contains('- [ ] Three\n    More\n'));
    await tester.enterText(_field('todo-notes'), 'Last');
    await _tap(tester, 'side-list-Home');
    expect(_text(tester), contains('- [ ] One 📅 2026-11-29\n    Last\n'), reason: 'another list shown');
    await closeApp(tester);
  });

  testWidgets('the window made narrow, or the app left, with words typed: written', (tester) async {
    await _pump(tester);
    await _tap(tester, 'todo-Two');
    await tester.enterText(_field('todo-notes'), 'Some notes');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(_text(tester), contains('- [ ] Two 📅 2026-11-30\n    Some notes\n'));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.enterText(_field('todo-notes'), 'Other notes');
    tester.view.physicalSize = Size(834 * tester.view.devicePixelRatio, 800 * tester.view.devicePixelRatio);
    await tester.pumpAndSettle();
    expect(_key('todo-details'), findsNothing);
    expect(_text(tester), contains('- [ ] Two 📅 2026-11-30\n    Other notes\n'));
    await closeApp(tester);
  });

  testWidgets('↑ and ↓ pick, Space ticks and goes on from there, Esc closes', (tester) async {
    await _pump(tester);
    await _tap(tester, 'todo-One');
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(_picked(tester), 'Two');
    await _press(tester, LogicalKeyboardKey.space);
    expect(_text(tester), contains('- [x] Two'));
    expect(_key('todo-Two'), findsNothing, reason: 'the done ones are folded');
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(_picked(tester), 'Three', reason: 'the one that took its place');
    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(_picked(tester), 'One');
    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(_picked(tester), 'One', reason: 'the first stays');
    await _press(tester, LogicalKeyboardKey.escape);
    expect(_key('todo-details'), findsNothing);
    await closeApp(tester);
  });

  testWidgets("the keys are a field's while it is typed in; Esc gives them back to the list", (tester) async {
    await _pump(tester);
    await _tap(tester, 'todo-One');
    await _tap(tester, 'todo-notes');
    await tester.enterText(_field('todo-notes'), 'Notes');
    await tester.pump(); // laid out before the caret moves in it
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.space);
    expect(_picked(tester), 'One');
    expect(_text(tester), isNot(contains('[x]')));
    await _press(tester, LogicalKeyboardKey.escape);
    expect(_text(tester), contains('    Notes\n'));
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(_picked(tester), 'Two');
    await closeApp(tester);
  });

  testWidgets('an arrow scrolls the to-do it picks into view', (tester) async {
    await _pump(tester, todo: '## Inbox\n\n${[for (var i = 0; i < 40; i++) '- [ ] To-do $i\n'].join()}');
    await _tap(tester, 'todo-To-do 0');
    for (var i = 0; i < 25; i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(_picked(tester), 'To-do 25');
    expect(_key('todo-To-do 25').hitTestable(), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('changed in the note meanwhile: the details follow, not over what is typed', (tester) async {
    await _pump(tester);
    await _tap(tester, 'todo-Two');
    await tester.enterText(_field('todo-notes'), 'Mine');
    _change(tester, 'Two', 'Both');
    await tester.pumpAndSettle();
    expect(_typed(tester, 'todo-title'), 'Both');
    expect(_typed(tester, 'todo-notes'), 'Mine');
    await _tap(tester, 'todo-One');
    expect(_text(tester), contains('- [ ] Both 📅 2026-11-30\n    Mine\n'));

    _change(tester, '- [ ] One 📅 2026-11-29\n', '');
    await tester.pumpAndSettle();
    expect(_key('todo-details'), findsNothing, reason: 'the to-do is gone');
    await closeApp(tester);
  });

  testWidgets('gone from the note with words typed: kept as a new to-do; nothing typed, nothing added', (
    tester,
  ) async {
    await _pump(tester);
    await _tap(tester, 'todo-Two');
    await tester.enterText(_field('todo-notes'), 'Mine');
    _change(tester, '- [ ] Two 📅 2026-11-30\n', '');
    await tester.pumpAndSettle();
    expect(_key('todo-details'), findsNothing);
    expect(_text(tester), contains('- [ ] Three\n- [ ] Two 📅 2026-11-30\n    Mine\n'));

    await _tap(tester, 'todo-One');
    _change(tester, '- [ ] One 📅 2026-11-29\n', '');
    await tester.pumpAndSettle();
    expect(_text(tester), isNot(contains('One')));

    await _tap(tester, 'todo-Three');
    await tester.enterText(_field('todo-notes'), 'Typed, then deleted here');
    await _tap(tester, 'todo-delete');
    expect(_key('todo-details'), findsNothing);
    expect(_text(tester), isNot(contains('Three')));
    expect(_text(tester), isNot(contains('deleted here')));
    await closeApp(tester);
  });

  testWidgets('another screen shown with words typed: written', (tester) async {
    await _pump(tester);
    await _tap(tester, 'todo-Two');
    await tester.enterText(_field('todo-notes'), 'Some notes');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(_key('todo-details').hitTestable(), findsNothing);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(_text(tester), contains('- [ ] Two 📅 2026-11-30\n    Some notes\n'));
    await closeApp(tester);
  });

  testWidgets('the arrows go on after a change in the details, by a menu or a click beside a field', (
    tester,
  ) async {
    await _pump(tester);
    await _tap(tester, 'todo-One');
    await _tap(tester, 'flag');
    await _tap(tester, 'flag-flagged');
    expect(_text(tester), contains('- [ ] One 📅 2026-11-29 ⏫\n'));
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(_picked(tester), 'Two');
    await _tap(tester, 'todo-title');
    await _tap(tester, 'todo-details-check');
    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(_picked(tester), 'One');
    await closeApp(tester);
  });
}
