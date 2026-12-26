// Arrows on the board, on a fake vault: a side dot of the selected card pulled onto another
// card connects them; pulled onto the board it makes a connected text card, edited at once;
// the selected arrow's end dragged to another card re-attaches it; a double tap on an arrow
// types its label; a mouse over a card shows its dots. Each is one undo step.
import 'dart:convert';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/board_selection.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/editor/editor.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../editor/support.dart' show insert, send;
import '../shell/support.dart';
import 'board_bar_test.dart' show tapDone;

final path = VaultPath('Map.canvas');

Map<String, Object> card(String id, int x, int y, int w, int h) => {
  'id': id,
  'type': 'text',
  'text': id,
  'x': x,
  'y': y,
  'width': w,
  'height': h,
};

final map = jsonEncode({
  'nodes': [card('a', 0, 0, 200, 80), card('b', 300, 0, 120, 80), card('c', 0, 240, 160, 80)],
  'edges': [
    {'id': 'e', 'fromNode': 'a', 'fromSide': 'right', 'toNode': 'b', 'toSide': 'left'},
  ],
});

Future<CanvasBoardState> openMap(WidgetTester tester) async {
  await pumpNoteDuo(tester, await hostWith({'Map.canvas': map}), alphaOpen());
  tabsOf(tester).open(CanvasDestination(path));
  await tester.pumpAndSettle();
  final state = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
  state.viewport.set(1, const Offset(100, 100));
  await tester.pump();
  return state;
}

Offset at(WidgetTester tester, double x, double y) =>
    tester.getTopLeft(find.byType(CanvasBoard)) + Offset(100 + x, 100 + y);

CanvasDoc docOf(CanvasBoardState s) => s.widget.document.doc!;

/// A drag in canvas points, in small steps (a pull follows the pointer).
Future<void> drag(
  WidgetTester tester,
  Offset from,
  Offset to, {
  PointerDeviceKind kind = PointerDeviceKind.touch,
}) async {
  final g = await tester.startGesture(at(tester, from.dx, from.dy), kind: kind);
  for (var i = 1; i <= 8; i++) {
    final p = Offset.lerp(from, to, i / 8)!;
    await g.moveTo(at(tester, p.dx, p.dy));
    await tester.pump();
  }
  await g.up();
  await tester.pump();
}

Future<void> undo() async {
  await simulateKeyDownEvent(LogicalKeyboardKey.metaLeft);
  await simulateKeyDownEvent(LogicalKeyboardKey.keyZ);
  await simulateKeyUpEvent(LogicalKeyboardKey.keyZ);
  await simulateKeyUpEvent(LogicalKeyboardKey.metaLeft);
}

void main() {
  testWidgets('a side dot pulled onto another card connects them, one undo step', (tester) async {
    final s = await openMap(tester);
    await tester.tapAt(at(tester, 100, 40));
    await tester.pump();
    expect(s.board.selection, CanvasSelection(nodes: {'a'}));

    await drag(tester, const Offset(100, 96), const Offset(80, 280));
    final edge = docOf(s).edges.last;
    expect(
      (edge.fromNode, edge.fromSide, edge.toNode, edge.toSide),
      ('a', CanvasSide.bottom, 'c', CanvasSide.top),
    );
    expect(s.board.selection, CanvasSelection(edges: {edge.id}));
    expect(s.board.pull, isNull);

    await undo();
    await tester.pump();
    expect(docOf(s).edges.map((e) => e.id), ['e']);
  });

  testWidgets('pulled onto the board: a connected text card, edited; empty, it goes again', (tester) async {
    final s = await openMap(tester);
    await tester.tapAt(at(tester, 100, 40));
    await tester.pump();
    await drag(tester, const Offset(100, 96), const Offset(330, 200));
    expect(find.byType(NoteEditor), findsOneWidget);
    final id = s.board.editing!;
    final edge = docOf(s).edges.last;
    expect((edge.fromNode, edge.toNode, edge.toSide), ('a', id, CanvasSide.top));
    final editor = tester.state<NoteEditorState>(find.byType(NoteEditor));
    await send(tester, editor, insert(editor, 'Next'));
    await tapDone(tester);
    await tester.pump();
    expect(docOf(s).node(id)!.text, 'Next');

    await undo();
    await tester.pump();
    expect(
      (docOf(s).nodes.length, docOf(s).edges.length),
      (3, 1),
      reason: 'the card and its arrow, one step',
    );

    s.viewport.set(1, const Offset(100, 100)); // editing the new card moved the view
    await tester.pump(const Duration(milliseconds: 400)); // no double tap with the first tap
    await tester.tapAt(at(tester, 100, 40));
    await tester.pump();
    await drag(tester, const Offset(100, 96), const Offset(330, 200));
    await tapDone(tester);
    await tester.pump();
    expect(
      (docOf(s).nodes.length, docOf(s).edges.length),
      (3, 1),
      reason: 'left empty: dropped with its arrow',
    );
    await tester.pump(const Duration(milliseconds: 300)); // forui's press timer
  });

  testWidgets('the selected arrow’s end dragged to another card re-attaches it', (tester) async {
    final s = await openMap(tester);
    s.board.selection = CanvasSelection(edges: {'e'});
    await tester.pump();
    await drag(tester, const Offset(300, 40), const Offset(80, 280));
    final e = docOf(s).edge('e')!;
    expect((e.fromNode, e.toNode), ('a', 'c'));
    await undo();
    await tester.pump();
    expect(docOf(s).edge('e')!.toNode, 'b');
  });

  testWidgets('a double tap on an arrow types its label', (tester) async {
    final s = await openMap(tester);
    await tester.tapAt(at(tester, 250, 40));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(at(tester, 250, 40));
    await tester.pump();
    await tester.pump();
    expect(s.board.labelEditing, (id: 'e', group: false));
    await tester.enterText(find.byKey(const Key('canvas-label-field')), 'leads to');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(s.board.labelEditing, isNull);
    expect(docOf(s).edge('e')!.label, 'leads to');
    await tester.pump(const Duration(seconds: 1));
    final saved = CanvasDoc.decode(await sessionOf(tester).vault.readText(path));
    expect(saved.edge('e')!.label, 'leads to');
    await undo();
    await tester.pump();
    expect(docOf(s).edge('e')!.label, isNull);
  });

  testWidgets('a mouse over a card shows its dots; one is pulled without selecting first', (tester) async {
    final s = await openMap(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: at(tester, 250, 200));
    await mouse.moveTo(at(tester, 100, 40));
    await tester.pump();
    expect(s.board.hovered, 'a');
    await mouse.moveTo(at(tester, 250, 200));
    await tester.pump();
    expect(s.board.hovered, isNull);
    await mouse.removePointer();

    await tester.createGesture(kind: PointerDeviceKind.mouse).then((m) async {
      await m.addPointer(location: at(tester, 100, 40));
      await m.moveTo(at(tester, 100, 50));
      await tester.pump();
      await m.removePointer();
    });
    await drag(tester, const Offset(100, 96), const Offset(80, 280), kind: PointerDeviceKind.mouse);
    expect(docOf(s).edges.length, 2);
  });
}
