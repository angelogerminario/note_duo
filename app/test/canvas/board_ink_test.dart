// Ink on the board (CANVAS.md §3–4), on a fake vault: the pen draws into a new drawing and a
// stroke nearby joins it, one undo step each; the highlighter with a style from its menu; the
// eraser, one undo step; tool keys and esc; a narrow board's + menu.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/board_selection.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/ink/ink_tool.dart';

import 'board_bar_test.dart' show at, choose, docOf, key, openMap;

List<CanvasNode> drawings(CanvasBoardState s) => [
  for (final n in docOf(s).nodes)
    if (n.isInk) n,
];

/// A mouse stroke from canvas point ([x], [y]) [dx] to the right.
Future<void> stroke(WidgetTester tester, double x, double y, {double dx = 120}) async {
  final g = await tester.createGesture(kind: PointerDeviceKind.mouse);
  final from = at(tester, x, y);
  await g.down(from, timeStamp: Duration.zero);
  for (var i = 1; i <= 12; i++) {
    await g.moveTo(from + Offset(dx * i / 12, 0), timeStamp: Duration(milliseconds: 8 * i));
  }
  await g.up(timeStamp: const Duration(milliseconds: 120));
  await tester.pump();
}

void main() {
  testWidgets('the pen draws into a new drawing; a stroke nearby joins it; undo', (tester) async {
    final s = await openMap(tester);
    await tester.tap(find.byKey(const Key('canvas-tool-pen')));
    await tester.pump();
    expect(s.board.tool, CanvasTool.pen);

    await stroke(tester, 0, 150);
    final drawing = drawings(s).single;
    final first = drawing.ink!.strokes.single;
    expect((first.tool, first.width, first.color), (InkTool.pen, 3.0, null));
    expect(s.board.selection.isEmpty, isTrue); // drawing selects nothing

    await stroke(tester, 0, 170);
    expect(drawings(s).single.ink!.strokes, hasLength(2));
    await stroke(tester, 0, 600);
    expect(drawings(s), hasLength(2));

    await key(LogicalKeyboardKey.keyZ, meta: true);
    await key(LogicalKeyboardKey.keyZ, meta: true);
    await tester.pump();
    expect(drawings(s).single.ink!.strokes, hasLength(1));
    await tester.pump(const Duration(milliseconds: 300)); // forui's press timer
  });

  testWidgets('the highlighter draws with the color and width picked in its panel', (tester) async {
    final s = await openMap(tester);
    await tester.tap(find.byKey(const Key('canvas-tool-marker')));
    await tester.pump();
    // The picked tool, tapped again: its panel, which stays open for both picks.
    await choose(tester, 'canvas-tool-marker', 'ink-color-5');
    // The width slider's far end: the widest.
    await tester.tapAt(tester.getRect(find.byKey(const Key('ink-width'))).centerRight - const Offset(1, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300)); // forui's press timer
    expect(s.board.styleOf(CanvasTool.marker), (color: CanvasColor.preset(5), width: markerWidths.max));
    expect(s.board.styleOf(CanvasTool.pen), defaultPenStyle);

    await stroke(tester, 0, 150);
    final ink = drawings(s).single.ink!.strokes.single;
    expect((ink.tool, ink.width, ink.color), (InkTool.marker, markerWidths.max, CanvasColor.preset(5)));
  });

  testWidgets('a pen type draws its own strokes; Shapes (S) draws an arrow as one fineliner stroke', (
    tester,
  ) async {
    final s = await openMap(tester);
    s.board
      ..tool = CanvasTool.pen
      ..penType = InkTool.fountain;
    await tester.pump();
    await stroke(tester, 0, 150);
    expect(drawings(s).single.ink!.strokes.single.tool, InkTool.fountain);

    await key(LogicalKeyboardKey.keyS);
    await tester.pump();
    expect(s.board.tool, CanvasTool.shapes);
    expect(s.board.shape, InkShape.arrow, reason: 'the first kind picked: an arrow');
    await stroke(tester, 0, 600, dx: 200);
    final arrow = drawings(s).last.ink!;
    final drawn = arrow.placement(drawings(s).last.frame).strokeToCanvas(arrow.strokes.single);
    expect((drawn.tool, drawn.width), (InkTool.fineliner, defaultShapeStyle.width));
    expect(drawn.points.length ~/ 3, 5, reason: 'shaft and two barbs');
    expect(drawn.points[0], closeTo(0, 0.2));
    expect(drawn.points[3], closeTo(200, 0.2));
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('the Eraser cuts the strokes it crosses, one undo step per touch', (tester) async {
    final s = await openMap(tester);
    s.focusBoard();
    await tester.pump();
    await key(LogicalKeyboardKey.keyP);
    await tester.pump();
    await stroke(tester, 0, 150);
    await stroke(tester, 0, 170);
    await key(LogicalKeyboardKey.keyE);
    await tester.pump();
    expect(s.board.eraser, EraserKind.partial, reason: 'the default');
    final g = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await g.down(at(tester, 60, 130), timeStamp: Duration.zero);
    for (var i = 1; i <= 10; i++) {
      await g.moveTo(at(tester, 60, 130 + 6.0 * i), timeStamp: Duration(milliseconds: 8 * i));
    }
    await g.up(timeStamp: const Duration(milliseconds: 100));
    await tester.pump();
    expect(drawings(s).single.ink!.strokes, hasLength(4), reason: 'each stroke in two');

    await key(LogicalKeyboardKey.keyZ, meta: true);
    await tester.pump();
    expect(drawings(s).single.ink!.strokes, hasLength(2));
  });

  testWidgets('the Object Eraser (the eraser’s panel) takes whole strokes, one undo step per touch', (
    tester,
  ) async {
    final s = await openMap(tester);
    s.focusBoard(); // a touch on the board takes the keyboard
    await tester.pump();
    await key(LogicalKeyboardKey.keyP);
    await tester.pump();
    await stroke(tester, 0, 150);
    await stroke(tester, 0, 170);
    expect(drawings(s).single.ink!.strokes, hasLength(2));

    await key(LogicalKeyboardKey.keyE);
    await tester.pump();
    expect(s.board.tool, CanvasTool.eraser);
    // The eraser tapped again: its panel, the Object Eraser.
    await tester.tap(find.byKey(const Key('canvas-tool-eraser')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('eraser-panel')), findsOneWidget);
    await tester.tap(find.byKey(const Key('eraser-stroke')));
    await tester.pumpAndSettle();
    expect(s.board.eraser, EraserKind.stroke);
    expect(find.text('Object Eraser: erases whole strokes'), findsOneWidget);
    // Down through both strokes: the drawing goes.
    final g = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await g.down(at(tester, 60, 130), timeStamp: Duration.zero);
    for (var i = 1; i <= 10; i++) {
      await g.moveTo(at(tester, 60, 130 + 6.0 * i), timeStamp: Duration(milliseconds: 8 * i));
    }
    await g.up(timeStamp: const Duration(milliseconds: 100));
    await tester.pump();
    expect(drawings(s), isEmpty);

    await key(LogicalKeyboardKey.keyZ, meta: true);
    await tester.pump();
    expect(drawings(s).single.ink!.strokes, hasLength(2));
  });

  testWidgets('tool keys; esc goes back to Select; a drawing tool ends editing', (tester) async {
    final s = await openMap(tester);
    s.focusBoard(); // a touch on the board takes the keyboard
    await tester.pump();
    for (final (k, tool) in [
      (LogicalKeyboardKey.keyH, CanvasTool.marker),
      (LogicalKeyboardKey.keyE, CanvasTool.eraser),
      (LogicalKeyboardKey.keyV, CanvasTool.select),
      (LogicalKeyboardKey.keyP, CanvasTool.pen),
    ]) {
      await key(k);
      expect(s.board.tool, tool);
    }
    // The Pencil's double tap: the eraser and back to the pen.
    s.board.toggleEraser();
    expect(s.board.tool, CanvasTool.eraser);
    s.board.toggleEraser();
    expect(s.board.tool, CanvasTool.pen);

    await key(LogicalKeyboardKey.escape);
    expect(s.board.tool, CanvasTool.select);

    // ↩ edits the selected card; P ends that (the card's keys are its own meanwhile).
    s.board.selectNode('a');
    await key(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(s.board.editing, 'a');
    s.commands.selectTool(CanvasTool.pen);
    await tester.pump();
    expect(s.board.editing, isNull);

    // ↩ on the one selected arrow: its label. G groups only a selection.
    s.endEditing();
    s.board.selection = const CanvasSelection(edges: {'e'});
    await tester.pump();
    await key(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(s.board.labelEditing, (id: 'e', group: false));
    s.endEditing();
    s.board.clear();
    await tester.pump();
    final count = docOf(s).nodes.length;
    await key(LogicalKeyboardKey.keyG);
    await tester.pump();
    expect(docOf(s).nodes, hasLength(count));

    // T adds a text card in the middle of the view, edited.
    s.commands.selectTool(CanvasTool.select);
    await key(LogicalKeyboardKey.escape);
    await key(LogicalKeyboardKey.keyT);
    await tester.pump();
    expect(s.board.editing, isNotNull);
  });

  testWidgets('a narrow board folds the add buttons into a + page; an add goes back', (tester) async {
    final s = await openMap(tester, size: const Size(340, 800));
    expect(find.byKey(const Key('canvas-add-text')), findsNothing);
    final before = docOf(s).nodes.length;
    await choose(tester, 'canvas-add-menu', 'canvas-add-text');
    expect(docOf(s).nodes, hasLength(before + 1));
    expect(s.board.editing, isNotNull);
    s.endEditing();
    s.board.clear();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('canvas-add-text')), findsNothing, reason: 'the main page again');
    expect(find.byKey(const Key('canvas-tool-pen')), findsOneWidget);

    await choose(tester, 'canvas-add-menu', 'canvas-add-back');
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('canvas-tool-pen')), findsOneWidget, reason: '‹ goes back');
  });
}
