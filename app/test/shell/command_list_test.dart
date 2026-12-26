// The one list of commands (internal 1734): the keys and the menus run what the palette offers, and
// only while it applies.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/shell/app_keys.dart';
import 'package:note_duo/shell/app_screen.dart';
import 'package:note_duo/shell/command_list.dart';
import 'package:note_duo/shell/workspace_shortcuts.dart';

import 'support.dart';

void main() {
  const notes = {'A.md': '# A', 'B.md': '# B'};
  const wide = Size(1100, 900);

  List<String> ids(WidgetTester tester) {
    final state = tester.state<ConsumerState>(find.byType(WorkspaceShortcuts));
    return [for (final c in appCommands(state.context, state.ref)) c.id];
  }

  testWidgets('each command is there once, and every key belongs to one', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: wide);
    tabsOf(tester)
      ..open(note('A.md'))
      ..open(note('B.md'), newTab: true)
      ..closeActiveTab()
      ..open(note('B.md'), newTab: true)
      ..open(note('A.md'))
      ..open(note('B.md'))
      ..goBack();
    await tester.pumpAndSettle();
    final now = ids(tester);
    expect(now.toSet().length, now.length);
    final here = AppScreen.notes.command;
    expect({...now, here}, containsAll(AppKeys.commands.keys));
    await closeApp(tester);
  });

  testWidgets('⌘W and ⌘[ on To-do leave the notes’ tabs alone', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: wide);
    tabsOf(tester)
      ..open(note('A.md'))
      ..open(note('B.md'), newTab: true)
      ..open(note('A.md'));
    await tester.pumpAndSettle();
    final before = workspaceOf(tester);

    await press(tester, LogicalKeyboardKey.digit2, control: true);
    expect(find.byKey(const Key('todo-screen')), findsOneWidget);
    expect(ids(tester), isNot(contains('app.closeTab')));
    await press(tester, LogicalKeyboardKey.keyW, meta: true);
    await press(tester, LogicalKeyboardKey.bracketLeft, meta: true);
    expect(workspaceOf(tester).tabs.length, before.tabs.length);
    expect(workspaceOf(tester).current, before.current);

    await press(tester, LogicalKeyboardKey.digit1, control: true);
    await press(tester, LogicalKeyboardKey.bracketLeft, meta: true);
    expect(workspaceOf(tester).current, note('B.md'));
    await press(tester, LogicalKeyboardKey.keyW, meta: true);
    expect(workspaceOf(tester).tabs.length, before.tabs.length - 1);
    await closeApp(tester);
  });
}
