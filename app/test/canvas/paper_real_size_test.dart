// Paper feels like a real sheet (CANVAS.md §2 "On paper", "How a board opens"):
// the page across each device's window and staying so when the window changes, pens in
// millimetres, and an old file with its lines and its writing where they were.
import 'dart:ui';

import 'package:flutter/widgets.dart' show Key, MediaQuery, ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/ink/ink_measure.dart';
import 'package:note_duo/ink/ink_tool.dart';
import 'package:note_duo/surface/paper_limits.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';
import 'board_bar_test.dart' show docOf;

const _mm = CanvasPaper.pointsPerMm;

/// A paper canvas as the app wrote them before `rule`: a stroke on the page's third line.
const _old =
    '{\n'
    '\t"nodes":[\n'
    '\t\t{"id":"p","type":"group","label":"Pages","noteduo":{"pages":{"v":1,"size":"a4","w":595,"h":842,'
    '"style":"lined"}},"x":0,"y":0,"width":595,"height":1708},\n'
    '\t\t{"id":"d","type":"group","label":"Drawing","noteduo":{"ink":{"v":1,"x":100,"y":100,"w":100,"h":20,'
    '"strokes":[{"t":"pen","s":3,"p":"1000 1200 128 500 -100 0 500 100 0"}]}},"x":100,"y":100,"width":100,"height":20}\n'
    '\t],\n'
    '\t"edges":[]\n'
    '}';

Future<CanvasBoardState> _open(WidgetTester tester, String text, Size size) async {
  await pumpNoteDuo(tester, await hostWith({'Paper.canvas': text}), alphaOpen(), size: size);
  tabsOf(tester).open(CanvasDestination(VaultPath('Paper.canvas')));
  await tester.pumpAndSettle();
  return tester.state<CanvasBoardState>(find.byType(CanvasBoard));
}

String get _new => CanvasDoc(paper: CanvasPaper(id: 'p', count: 3).withStyle(PaperStyle.lined)).encode();

Rect _page(WidgetTester tester, [int i = 0]) => tester.getRect(find.byKey(ValueKey('paper-page-$i')));
Rect _board(WidgetTester tester) => tester.getRect(find.byType(CanvasBoard));

void main() {
  test('pens in millimetres: the defaults on the sliders, a step at a time, in words', () {
    const paper = InkMeasure.paper;
    expect(paper.styleOf(InkTool.pen).width, closeTo(0.5 * _mm, 1e-9));
    for (final tool in InkTool.values) {
      final range = paper.widthsOf(tool), usual = paper.styleOf(tool).width;
      expect(paper.widthAt(tool, sliderAt(range, usual)), closeTo(usual, 1e-9), reason: tool.name);
      expect(paper.widthAt(tool, 0), closeTo(range.min, 1e-9), reason: tool.name);
      expect(paper.widthAt(tool, 1), closeTo(range.max, 1e-9), reason: tool.name);
    }
    expect(paper.say(0.35 * _mm), '0.35 mm');
    expect(paper.say(10 * _mm), '10 mm');
    expect(paper.say(0.5 * _mm, spoken: true), '0.5 millimeters');
    expect(InkMeasure.points.say(3), '3 pt');
    expect(InkMeasure.points.say(0.5), '0.5 pt');
  });

  for (final (name, size) in [
    ('the folded Duo', const Size(461, 669)),
    ('the open Duo', const Size(951, 669)),
    ('an iPad', const Size(820, 1180)),
    ('a Mac window', const Size(1512, 900)),
  ]) {
    testWidgets('on $name the page opens as wide as the board but for its edges, at most twice its points', (
      tester,
    ) async {
      final s = await _open(tester, _new, size);
      final board = _board(tester), page = _page(tester);
      expect(page.center.dx, closeTo(board.center.dx, 0.5));
      expect(page.width, closeTo((595 * paperAcrossZoom).clamp(0, board.width - 2 * paperEdge), 0.5));
      expect(s.viewport.scale, lessThanOrEqualTo(paperAcrossZoom));
    });
  }

  testWidgets('unfolded and folded, the page stays across, in the same frame, at the same line', (
    tester,
  ) async {
    final s = await _open(tester, _new, const Size(461, 669));
    s.viewport.panBy(const Offset(0, -900));
    await tester.pump();
    // Under what the title takes at the top.
    double line() => s.viewport.toWorld(Offset(0, MediaQuery.paddingOf(s.context).top + paperPadding)).dy;
    final before = line();
    for (final width in [560.0, 520.0, 951.0, 461.0]) {
      tester.view.physicalSize = Size(width, 669) * tester.view.devicePixelRatio;
      await tester.pump();
      expect(_page(tester, 1).left, closeTo(_board(tester).left + paperEdge, 0.5), reason: '$width');
      expect(_page(tester, 1).width, closeTo(_board(tester).width - 2 * paperEdge, 0.5), reason: '$width');
      expect(line(), closeTo(before, 0.5), reason: '$width');
    }
    await tester.pumpAndSettle();
    expect(_page(tester, 1).width, closeTo(_board(tester).width - 2 * paperEdge, 0.5));
  });

  testWidgets('a tab come back to: across again though the window is another; zoomed in, as it was', (
    tester,
  ) async {
    final s = await _open(tester, _new, const Size(461, 669));
    final paper = docOf(s).paper!, small = s.viewport.scale;
    const window = Size(951, 669);
    s.placePaper(paper, window, (x: 297.5, y: 1200, scale: small));
    expect(
      s.viewport.scale,
      closeTo((951 - 2 * paperEdge) / 595, 1e-6),
      reason: 'left as wide as a folded Duo',
    );
    s.placePaper(paper, const Size(461, 669), (x: 297.5, y: 1200, scale: 951 / 595));
    expect(
      s.viewport.scale,
      closeTo((461 - 2 * paperEdge) / 595, 1e-6),
      reason: 'left as wide as an open one',
    );
    s.placePaper(paper, const Size(461, 669), (x: 150, y: 1200, scale: 3));
    expect(s.viewport.scale, 3);
    await tester.pumpAndSettle();
  });

  testWidgets('zoomed in, a new width keeps the zoom', (tester) async {
    final s = await _open(tester, _new, const Size(461, 669));
    s.viewport.zoomAround(const Offset(200, 300), 2);
    final scale = s.viewport.scale;
    await tester.pump();
    tester.view.physicalSize = const Size(520, 669) * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
    expect(s.viewport.scale, scale);
    s.commands.zoomToFit();
    await tester.pumpAndSettle();
    expect(_page(tester).width, closeTo(_board(tester).width - 2 * paperEdge, 0.5), reason: 'Zoom to Fit');
  });

  testWidgets('the pen writes 0.5 mm on paper; its panel says so', (tester) async {
    final s = await _open(tester, _new, const Size(590, 1200));
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const Key('canvas-tool-pen')));
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.text('0.5 mm'), findsOneWidget);
    s.board.styling = null;
    await tester.pump(const Duration(milliseconds: 500));
    final from = _board(tester).topLeft + s.viewport.toScreen(const Offset(100, 300));
    final g = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await g.down(from, timeStamp: Duration.zero);
    for (var i = 1; i <= 12; i++) {
      await g.moveTo(from + Offset(10.0 * i, 0), timeStamp: Duration(milliseconds: 8 * i));
    }
    await g.up(timeStamp: const Duration(milliseconds: 120));
    await tester.pump(const Duration(milliseconds: 300));
    final stroke = docOf(s).nodes.singleWhere((n) => n.isInk).ink!.strokes.single;
    expect(stroke.width, closeTo(0.5 * _mm, 0.01));
  });

  testWidgets('an old file: its lines and its stroke where they were on the page, nothing written', (
    tester,
  ) async {
    final s = await _open(tester, _old, const Size(951, 669));
    final doc = docOf(s), paper = doc.paper!;
    expect((paper.width, paper.height, paper.spacing), (595, 842, 24));
    final node = doc.nodes.single;
    final stroke = node.ink!.placement(node.frame).strokeToCanvas(node.ink!.strokes.single);
    expect(stroke.points.sublist(0, 2), [100, 120], reason: 'on the third line: 72 + 2 × 24');
    expect(stroke.width, 3);
    // On the screen: the same share of the page across and down.
    final page = _page(tester), at = _board(tester).topLeft + s.viewport.toScreen(const Offset(100, 120));
    expect((at.dx - page.left) / page.width, closeTo(100 / 595, 1e-3));
    expect((at.dy - page.top) / page.height, closeTo(120 / 842, 1e-3));
    expect(doc.encode(), _old);
    expect(await sessionOf(tester).vault.readText(VaultPath('Paper.canvas')), _old);
  });
}
