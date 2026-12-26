// A canvas's web card loads its page as the settings say. Widget tests have no web view: what is checked is
// whether the card would load, and its button.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';

import '../shell/support.dart';
import 'board_cards_test.dart' show files, path, select;

void main() {
  final button = find.byKey(const Key('show-web-page'));

  Future<ProviderContainer> open(WidgetTester tester, String choice) async {
    await pumpNoteDuo(
      tester,
      await hostWith(files),
      alphaOpen(),
      preferences: MemoryPreferencesStore({'web.content': choice}),
    );
    tabsOf(tester).open(CanvasDestination(path));
    await tester.pumpAndSettle();
    final board = find.byType(CanvasBoard);
    tester.state<CanvasBoardState>(board).viewport.set(1, const Offset(100, 100));
    await tester.pump();
    return ProviderScope.containerOf(tester.element(board));
  }

  testWidgets('Ask: the selected card has a button, which loads that page only', (tester) async {
    final container = await open(tester, 'ask');
    await select(tester, 300, 50);
    await tester.pumpAndSettle();
    expect(container.read(webLoadsProvider('https://obsidian.md')), isFalse);
    await tester.tap(button.last);
    await tester.pumpAndSettle();
    expect(container.read(webLoadsProvider('https://obsidian.md')), isTrue);
    expect(container.read(webLoadsProvider('https://example.com')), isFalse);
    expect(button, findsNothing);
    await closeApp(tester);
  });

  testWidgets('Never: no button; Always: no question', (tester) async {
    for (final (choice, loads) in [('never', false), ('always', true)]) {
      final container = await open(tester, choice);
      await select(tester, 300, 50);
      await tester.pumpAndSettle();
      expect(container.read(webLoadsProvider('https://obsidian.md')), loads);
      expect(button, findsNothing);
      await closeApp(tester);
    }
  });
}
