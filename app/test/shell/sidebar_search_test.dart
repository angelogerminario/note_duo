// The sidebar's Search is a row that opens the search; its shortcut again closes
// it, the palette's takes its place.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

final _dialog = find.byKey(const Key('command-dialog'));
final _notes = find.text('Find or create a note'), _commands = find.text('Type a command');

void main() {
  Future<void> show(WidgetTester tester) async =>
      pumpNoteDuo(tester, await hostWith({'Ideas.md': '# Ideas'}), alphaOpen(), size: const Size(1100, 900));

  testWidgets('Search in the sidebar opens the search over the page, the list stays', (tester) async {
    await show(tester);
    await tester.tap(find.byKey(const Key('sidebar-search')));
    await tester.pumpAndSettle();
    expect(_dialog, findsOneWidget);
    expect(_notes, findsOneWidget);
    expect(find.byKey(const Key('sidebar-list')), findsOneWidget);
    await closeApp(tester);
  });

  for (final (name, key, words) in [
    ('⌘O', LogicalKeyboardKey.keyO, _notes),
    ('⌘P', LogicalKeyboardKey.keyP, _commands),
    ('⌘F on Home', LogicalKeyboardKey.keyF, _notes),
  ]) {
    testWidgets('$name again closes it; once more it is back', (tester) async {
      await show(tester);
      for (final there in [true, false, true]) {
        await press(tester, key, meta: true);
        await tester.pumpAndSettle();
        expect(words, there ? findsOneWidget : findsNothing);
        expect(_dialog, there ? findsOneWidget : findsNothing);
      }
      // Closed by hand: the next press opens it, not the one after.
      await press(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_dialog, findsNothing);
      await press(tester, key, meta: true);
      await tester.pumpAndSettle();
      expect(_dialog, findsOneWidget);
      await closeApp(tester);
    });
  }

  testWidgets('the other one’s shortcut takes its place', (tester) async {
    await show(tester);
    await press(tester, LogicalKeyboardKey.keyO, meta: true);
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.keyP, meta: true);
    await tester.pumpAndSettle();
    expect(_dialog, findsOneWidget);
    expect(_commands, findsOneWidget);
    await press(tester, LogicalKeyboardKey.keyO, meta: true);
    await tester.pumpAndSettle();
    expect(_dialog, findsOneWidget);
    expect(_notes, findsOneWidget);
    await closeApp(tester);
  });
}
