// Editing a card while the view moves: a zoom out while a card is edited stays (the board
// brought the card back on each rebuild while the keyboard was up, internal 414); in a wide
// window the editor's strip lies across the board's top, as over a note.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/design/design.dart' show ToolStrip;
import 'package:note_duo/editor/editor.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../editor/support.dart' show insert, send;
import '../shell/support.dart';

final path = VaultPath('Plan.canvas');
final plan = jsonEncode({
  'nodes': [
    {'id': 'a', 'type': 'text', 'text': 'Alpha', 'x': 0, 'y': 0, 'width': 240, 'height': 100},
  ],
  'edges': <Object>[],
});

Future<CanvasBoardState> openPlan(WidgetTester tester, {Size size = const Size(590, 1200)}) async {
  await pumpNoteDuo(tester, await hostWith({'Plan.canvas': plan}), alphaOpen(), size: size);
  tabsOf(tester).open(CanvasDestination(path));
  await tester.pumpAndSettle();
  final state = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
  state.viewport.set(1, const Offset(100, 100));
  await tester.pump();
  return state;
}

/// The on-screen keyboard, [height] points tall.
void keyboard(WidgetTester tester, double height) {
  tester.view.viewInsets = FakeViewPadding(bottom: height * tester.view.devicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
}

void main() {
  testWidgets('a card’s ＋: the panel takes the keyboard’s place, the board stays still', (tester) async {
    final s = await openPlan(tester, size: const Size(393, 852));
    s.edit('a');
    await tester.pump();
    await tester.pump();
    keyboard(tester, 300);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final offset = s.viewport.offset, scale = s.viewport.scale;
    await tester.tap(find.byKey(const ValueKey('toolbar Insert')));
    for (final height in [300.0, 150.0, 0.0]) {
      keyboard(tester, height);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect((s.viewport.offset, s.viewport.scale), (offset, scale));
    }
    await tester.tap(find.byKey(const ValueKey('toolbar Tag')));
    keyboard(tester, 300);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(s.board.editing, 'a');
    expect(tester.state<NoteEditorState>(find.byType(NoteEditor)).doc.text, contains('#'));
    expect((s.viewport.offset, s.viewport.scale), (offset, scale));
    await closeApp(tester);
  });

  testWidgets('a zoom out while a card is edited stays where it was put', (tester) async {
    final s = await openPlan(tester);
    s.edit('a');
    await tester.pump();
    await tester.pump();
    keyboard(tester, 300);
    await tester.pump();
    await tester.pump();
    expect(find.byType(NoteEditor), findsOneWidget);

    s.viewport.set(0.4, const Offset(40, 60)); // a pinch out
    await tester.pump();
    final editor = tester.state<NoteEditorState>(find.byType(NoteEditor));
    await send(tester, editor, insert(editor, 'x')); // the board builds again
    await tester.pump(const Duration(seconds: 1));
    expect(s.board.editing, 'a');
    expect(s.viewport.scale, 0.4, reason: 'not zoomed back to 75 %');
    expect(s.viewport.offset, const Offset(40, 60), reason: 'not panned back');
    await closeApp(tester);
  });

  testWidgets('in a wide window a card’s strip lies across the board’s top', (tester) async {
    final s = await openPlan(tester, size: const Size(1400, 800));
    s.edit('a');
    await tester.pump();
    await tester.pump();
    keyboard(tester, 300);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final board = tester.getRect(find.byType(CanvasBoard));
    final strip = tester.getRect(find.byType(ToolStrip));
    expect((strip.left, strip.top, strip.right), (board.left, board.top, board.right));
    expect(
      tester.getRect(find.byType(NoteEditor)).top,
      greaterThan(strip.bottom),
      reason: 'the card clear of it',
    );
    await tester.tap(find.byKey(const ValueKey('toolbar Bold')));
    await tester.pump();
    expect(s.board.editing, 'a', reason: 'the card stays the one edited');
    expect(tester.state<NoteEditorState>(find.byType(NoteEditor)).doc.text, contains('**'));
    await closeApp(tester);
  });
}
