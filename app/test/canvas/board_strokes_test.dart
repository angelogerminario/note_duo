// Each stroke an element of its own on the board, while the file keeps strokes together in
// drawings: a tap selects one stroke, a finger drags it once it is selected, a stroke dragged
// far away goes into a drawing of its own and one dropped near its drawing stays in it; a
// mouse rectangle picks strokes; Delete, a color and a corner act on the strokes selected
// only.
import 'dart:typed_data';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Key, Offset;
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/board_selection.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';
import 'board_editing_test.dart' show at, origin, shortcut;

final _path = VaultPath('Sketch.canvas');

/// A stroke from ([x0], [y0]) to ([x1], [y1]), 3 points wide.
InkStroke _line(double x0, double y0, double x1, double y1) => InkStroke(
  width: 3,
  points: Float64List.fromList([x0, y0, 0.5, (x0 + x1) / 2, (y0 + y1) / 2, 0.5, x1, y1, 0.5]),
);

/// A card, and one drawing (in the file) of three strokes side by side, at y 280…320.
final _sketch = () {
  var doc = CanvasDoc().add(
    CanvasNode(id: 'a', content: const TextContent('Card a'), frame: const CanvasRect(0, 0, 240, 100)),
  );
  for (final x in [0.0, 100.0, 200.0]) {
    doc = doc.addStroke(_line(x, 280, x + 40, 320), joinDistance: 200)!.doc;
  }
  return doc.encode();
}();

Future<CanvasBoardState> _open(WidgetTester tester) async {
  await pumpNoteDuo(tester, await hostWith({_path.value: _sketch}), alphaOpen());
  tabsOf(tester).open(CanvasDestination(_path));
  await tester.pumpAndSettle();
  final state = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
  state.viewport.set(1, origin(tester));
  await tester.pump();
  return state;
}

CanvasDoc _doc(CanvasBoardState s) => s.widget.document.doc!;

List<String> _drawings(CanvasBoardState s) => [
  for (final n in _doc(s).nodes)
    if (n.isInk) n.id,
];

Future<void> _mouseDrag(WidgetTester tester, Offset from, Offset to) async {
  final mouse = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
  await mouse.moveTo(Offset.lerp(from, to, 0.5)!);
  await mouse.moveTo(to);
  await mouse.up();
  await tester.pump();
}

void main() {
  testWidgets('a tap selects one stroke; a finger drags it once selected; far away, a drawing of its own', (
    tester,
  ) async {
    final state = await _open(tester);
    final id = _drawings(state).single;
    await tester.dragFrom(at(tester, 120, 300), const Offset(0, 40));
    await tester.pump();
    expect(
      state.viewport.offset,
      origin(tester) + const Offset(0, 40),
      reason: 'a stroke not selected: the board pans',
    );
    expect(state.board.selection.isEmpty, isTrue);
    state.viewport.set(1, origin(tester));
    await tester.pump();

    await tester.tapAt(at(tester, 120, 300));
    await tester.pump();
    expect(state.board.selection, CanvasSelection(strokes: {(node: id, index: 1)}));
    expect(find.byKey(const Key('canvas-selection-bar')), findsOneWidget);

    await tester.dragFrom(at(tester, 120, 300), const Offset(0, 300));
    await tester.pump();
    expect(_doc(state).node(id)!.ink!.strokes, hasLength(2), reason: 'the others stay in their drawing');
    final own = _drawings(state).singleWhere((d) => d != id);
    expect(_doc(state).node(own)!.ink!.strokes, hasLength(1));
    expect(_doc(state).placedStroke((node: own, index: 0))!.y(0), inInclusiveRange(578, 584));
    expect(state.board.selection, CanvasSelection(nodes: {own}));
    await tester.pump(const Duration(seconds: 1)); // the save's pause
    final file = CanvasDoc.decode(await sessionOf(tester).vault.readText(_path));
    expect(
      [for (final n in file.nodes) n.ink?.strokes.length],
      [null, 2, 1],
      reason: 'saved as two drawings',
    );

    await shortcut(tester, LogicalKeyboardKey.keyZ, meta: true);
    expect(_drawings(state), [id], reason: 'one undo step');
    expect(_doc(state).node(id)!.ink!.strokes, hasLength(3));
    await closeApp(tester);
  });

  testWidgets('a stroke dropped near its drawing stays in it (a mouse drags it at once)', (tester) async {
    final state = await _open(tester);
    final id = _drawings(state).single;
    await _mouseDrag(tester, at(tester, 120, 300), at(tester, 120, 320));
    expect(_drawings(state), [id]);
    expect(_doc(state).node(id)!.ink!.strokes, hasLength(3));
    expect(state.board.selection, CanvasSelection(strokes: {(node: id, index: 2)}), reason: 'now the last');
    expect(_doc(state).placedStroke((node: id, index: 2))!.y(0), inInclusiveRange(298, 304));
    expect(_doc(state).placedStroke((node: id, index: 1))!.x(0), 200, reason: 'the third, unchanged');
    await closeApp(tester);
  });

  testWidgets('a mouse rectangle picks strokes; a color and Delete for those only; one left is the drawing', (
    tester,
  ) async {
    final state = await _open(tester);
    final id = _drawings(state).single;
    await _mouseDrag(tester, at(tester, -20, 260), at(tester, 160, 340));
    expect(state.board.selection, CanvasSelection(strokes: {(node: id, index: 0), (node: id, index: 1)}));

    state.commands.setColor(const CanvasColor('1'));
    await tester.pump();
    expect([for (final s in _doc(state).node(id)!.ink!.strokes) s.color?.raw], ['1', '1', null]);

    await shortcut(tester, LogicalKeyboardKey.backspace);
    final left = _doc(state).node(id)!;
    expect(left.ink!.strokes, hasLength(1));
    expect(left.frame.left, 198, reason: 'the box shrinks to the stroke left');

    await tester.tapAt(at(tester, 220, 300));
    await tester.pump();
    expect(state.board.selection, CanvasSelection(nodes: {id}), reason: 'its only stroke: the drawing');
    await closeApp(tester);
  });

  testWidgets('the corner handle of a selected stroke resizes it, in its drawing', (tester) async {
    final state = await _open(tester);
    final id = _drawings(state).single;
    await tester.tapAt(at(tester, 120, 300));
    await tester.pump();
    final before = _doc(state).strokeBoundsOf({(node: id, index: 1)})!;
    await tester.dragFrom(at(tester, before.right, before.bottom), const Offset(44, 44));
    await tester.pump();
    expect(_drawings(state), [id]);
    expect(_doc(state).node(id)!.ink!.strokes, hasLength(3));
    expect(state.board.selection, CanvasSelection(strokes: {(node: id, index: 2)}));
    final after = _doc(state).strokeBoundsOf({(node: id, index: 2)})!;
    expect(after.width, greaterThan(before.width * 1.8));
    expect((after.left - before.left).abs(), lessThan(2), reason: 'the opposite corner stays');
    await closeApp(tester);
  });
}
