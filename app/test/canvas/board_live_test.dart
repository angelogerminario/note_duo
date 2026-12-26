// A selected note or web card is live: its body takes its own touches (a drag scrolls the note instead
// of moving the board), a drag on its title strip moves it, its corner handles still resize it; an
// unselected card and a text card work as before.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/editor/editor.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';
import 'board_cards_test.dart' show at, openCards, select;

CanvasRect frameOf(CanvasBoardState s, String id) => s.widget.document.doc!.node(id)!.frame;

void main() {
  testWidgets('a drag on a live note card’s body is the note’s; on one not selected, the board’s', (
    tester,
  ) async {
    final s = await openCards(tester);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.dragFrom(at(tester, 100, 60), const Offset(-60, -40));
    await tester.pumpAndSettle();
    expect(s.viewport.offset, isNot(const Offset(100, 100)), reason: 'not selected: the board pans');
    s.viewport.set(1, const Offset(100, 100));
    await tester.pump();

    await select(tester, 100, 60);
    expect(find.byType(NoteEditor), findsOneWidget, reason: 'live');
    await tester.dragFrom(at(tester, 100, 60), const Offset(-60, -40));
    await tester.pumpAndSettle();
    expect(s.viewport.offset, const Offset(100, 100), reason: 'the board stays');
    expect(frameOf(s, 'n'), const CanvasRect(0, 0, 200, 100), reason: 'the card stays');
    expect(s.board.editing, isNull, reason: 'a drag doesn’t type');
    await closeApp(tester);
  });

  testWidgets('a drag on a live card’s title strip moves it; its corner resizes it', (tester) async {
    final s = await openCards(tester);
    await select(tester, 100, 60);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.dragFrom(at(tester, 60, 12), const Offset(0, 300));
    await tester.pumpAndSettle();
    final moved = frameOf(s, 'n');
    expect(moved.top, greaterThan(250), reason: 'the strip moved the card');
    expect(moved.left, closeTo(0, 12));
    expect(s.viewport.offset, const Offset(100, 100));

    await tester.pump(const Duration(milliseconds: 400));
    await tester.dragFrom(at(tester, moved.right - 4, moved.bottom - 4), const Offset(80, 60));
    await tester.pumpAndSettle();
    final resized = frameOf(s, 'n');
    expect(resized.width, greaterThan(moved.width + 40), reason: 'the corner handle resizes it');
    expect(resized.top, moved.top);
    await closeApp(tester);
  });

  testWidgets('the ↗ in a live card’s strip opens it; a text card isn’t live', (tester) async {
    await openCards(tester);
    await select(tester, 360, 210); // the text card
    expect(find.byType(NoteEditor), findsNothing, reason: 'a text card is edited on a double tap');
    await select(tester, 100, 60);
    // By the corner, the board takes the tap (its handle's reach) and opens the card, as on the board.
    await tester.tap(find.byKey(const ValueKey('strip-open-n')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).current, NoteDestination(VaultPath('Idea.md')));
    expect(workspaceOf(tester).tabs, hasLength(1), reason: 'stacked on the board: a phone has no tabs');
    await closeApp(tester);
  });
}
