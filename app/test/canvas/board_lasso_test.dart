// The lasso on a board (CANVAS.md §3 "Lasso"), on a fake vault: drawn around cards, it selects
// those mostly inside (the selection's page shows); a drag inside the selection moves it, one
// undo step; on paper the lasso and the selection rectangle take only the page they started
// on.
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Key, MediaQuery;
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/ink/ink_tool.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';
import 'board_bar_test.dart' show at, docOf, key, openMap;

/// A mouse drag through [points] (screen points), the first pressed, the last released.
Future<void> trace(WidgetTester tester, List<Offset> points) async {
  final g = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await g.down(points.first, timeStamp: Duration.zero);
  for (final (i, p) in points.indexed.skip(1)) {
    await g.moveTo(p, timeStamp: Duration(milliseconds: 8 * i));
  }
  await g.up(timeStamp: Duration(milliseconds: 8 * points.length + 8));
  await tester.pump();
}

/// A closed loop around the rectangle from ([l], [t]) to ([r], [b]), mapped by [to]: from its
/// top left, or ([fromBottom]) its bottom right.
List<Offset> loop(
  Offset Function(double, double) to,
  double l,
  double t,
  double r,
  double b, {
  bool fromBottom = false,
}) {
  final corners = [(l, t), (r, t), (r, b), (l, b)];
  final order = fromBottom ? [...corners.sublist(2), ...corners.sublist(0, 2)] : corners;
  return [
    for (final (i, (x, y)) in [...order, order.first].indexed)
      if (i == 0)
        to(x, y)
      else ...[
        for (var k = 1; k <= 4; k++) Offset.lerp(to(order[i - 1].$1, order[i - 1].$2), to(x, y), k / 4)!,
      ],
  ];
}

void main() {
  testWidgets('the lasso selects the cards inside; a drag inside moves them, one undo step', (tester) async {
    final s = await openMap(tester);
    s.focusBoard();
    await tester.pump();
    await tester.tap(find.byKey(const Key('canvas-tool-lasso')));
    await tester.pump();
    expect(s.board.tool, CanvasTool.lasso);

    // Around a and b (the top row), not c below.
    await trace(tester, loop((x, y) => at(tester, x, y), -20, -20, 440, 120));
    expect(s.board.selection.nodes, {'a', 'b'});
    expect(s.board.lasso, isNull, reason: 'the path goes when it is let go');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('canvas-selection-bar')), findsOneWidget);

    await trace(tester, [for (var i = 0; i <= 10; i++) at(tester, 100, 40 + 10.0 * i)]);
    expect(docOf(s).node('a')!.frame.top, 100);
    expect(docOf(s).node('b')!.frame.top, 100);
    expect(docOf(s).node('c')!.frame.top, 240);
    expect(s.board.selection.nodes, {'a', 'b'}, reason: 'still selected, still the lasso');
    expect(s.board.tool, CanvasTool.lasso);

    await key(LogicalKeyboardKey.keyZ, meta: true);
    await tester.pump();
    expect(docOf(s).node('a')!.frame.top, 0);

    // Started outside the selection: a new lasso, the selection goes.
    await trace(tester, loop((x, y) => at(tester, x, y), -20, 220, 200, 340));
    expect(s.board.selection.nodes, {'c'});
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('on paper, the lasso and the selection rectangle take only the page they started on', (
    tester,
  ) async {
    // A4 pages: page 0 to 842, the gap to 866, page 1 from there.
    final text = CanvasDoc(
      nodes: [
        CanvasNode(id: 'low', content: const TextContent('low'), frame: const CanvasRect(100, 780, 100, 40)),
        CanvasNode(
          id: 'high',
          content: const TextContent('high'),
          frame: const CanvasRect(100, 880, 100, 40),
        ),
      ],
      paper: CanvasPaper(id: 'p', count: 2),
    ).encode();
    await pumpNoteDuo(
      tester,
      await hostWith({'Paper.canvas': text}),
      alphaOpen(),
      size: const Size(590, 1200),
    );
    tabsOf(tester).open(CanvasDestination(VaultPath('Paper.canvas')));
    await tester.pumpAndSettle();
    final s = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
    // Below a phone's bar at the top (internal 1047): the board's free room starts there.
    final top = MediaQuery.paddingOf(tester.element(find.byType(CanvasBoard))).top;
    s.viewport.set(1, Offset(0, top - 600));
    await tester.pump();
    Offset on(double x, double y) => tester.getTopLeft(find.byType(CanvasBoard)) + Offset(x, top + y - 600);

    s.board.tool = CanvasTool.lasso;
    await tester.pump();
    await trace(tester, loop(on, 60, 760, 260, 940));
    expect(s.board.selection.nodes, {'low'});
    await trace(tester, loop(on, 60, 760, 260, 940, fromBottom: true));
    expect(s.board.selection.nodes, {'high'});

    s.board
      ..tool = CanvasTool.select
      ..clear();
    await tester.pump();
    await trace(tester, [for (var i = 0; i <= 8; i++) Offset.lerp(on(260, 940), on(60, 760), i / 8)!]);
    expect(s.board.selection.nodes, {'high'}, reason: 'the rectangle started on page 1');
    await tester.pump(const Duration(milliseconds: 300));
  });
}
