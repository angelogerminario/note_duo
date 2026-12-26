// A paper canvas scrolls as a notebook and keeps its ink on the paper (CANVAS.md §4 "Paper"): the
// view stays on the pages (centred across while a page fits, zoomed out to 10 %, a column of small
// pages), a pan let go glides on and a touch stops it; a stroke drawn off a page is cut at its
// edge, one all off the pages draws nothing. An endless canvas has no edges.
import 'dart:ui';

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart' show EdgeInsets, Key, ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/surface/board_viewport.dart';
import 'package:note_duo/surface/paper_limits.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';
import 'board_bar_test.dart' show docOf;

const _view = Size(590, 1200);

/// Two A4 pages at (0, 0): 595 × 842, the second from 866 to 1708.
final _paper = CanvasPaper(id: 'p', count: 2);

Future<CanvasBoardState> _open(WidgetTester tester) async {
  final text = CanvasDoc(paper: _paper).encode();
  await pumpNoteDuo(tester, await hostWith({'Paper.canvas': text}), alphaOpen(), size: _view);
  tabsOf(tester).open(CanvasDestination(VaultPath('Paper.canvas')));
  await tester.pumpAndSettle();
  return tester.state<CanvasBoardState>(find.byType(CanvasBoard));
}

/// The board's screen point for canvas point ([x], [y]).
Offset _at(WidgetTester tester, CanvasBoardState s, double x, double y) =>
    tester.getTopLeft(find.byType(CanvasBoard)) + s.viewport.toScreen(Offset(x, y));

final class _Limits implements ViewLimits {
  @override
  double get minScale => 0.5;
  @override
  Offset clamp(double scale, Offset offset) => Offset(offset.dx.clamp(-100, 0), offset.dy.clamp(-1000, 0));
}

void main() {
  test('the least zoom: 10 %, less for a page wider than ten views', () {
    expect(paperMinScale(595, const Size(390, 800)), paperLeastZoom);
    expect(paperMinScale(595, const Size(1400, 900)), paperLeastZoom);
    expect(paperMinScale(14400, const Size(390, 800)), closeTo(390 / 14400, 1e-9));
  });

  test('the pages stay in view: centred across while they fit, held at the top and the bottom', () {
    const area = CanvasRect(0, 0, 595, 1708), view = Size(400, 800);
    const room = EdgeInsets.fromLTRB(16, 60, 16, 30);
    // At 0.5 the page (297.5) fits across: centred whatever the offset.
    expect(paperClamp(area, 0.5, const Offset(300, 0), view, room).dx, closeTo(51.25, 1e-9));
    // At 1 it is wider: its sides come no further in than the room.
    expect(paperClamp(area, 1, const Offset(50, 0), view, room).dx, 16);
    expect(paperClamp(area, 1, const Offset(-900, 0), view, room).dx, 400 - 16 - 595);
    // Its top no lower than the room at the top, its bottom no higher than the room at the bottom.
    expect(paperClamp(area, 1, const Offset(0, 200), view, room).dy, 60);
    expect(paperClamp(area, 1, const Offset(0, -5000), view, room).dy, 800 - 30 - 1708);
    expect(paperClamp(area, 1, const Offset(0, -300), view, room).dy, -300);
    // Shorter than the view: at the top.
    expect(paperClamp(const CanvasRect(0, 0, 100, 100), 1, const Offset(0, 500), view, room).dy, 60);
  });

  testWidgets('a viewport with limits: every move kept inside; a pan let go glides on; a touch stops it', (
    tester,
  ) async {
    final v = BoardViewport()
      ..limits = _Limits()
      ..glide = (speed) => FrictionSimulation(0.135, 0, speed, tolerance: const Tolerance(velocity: 20));
    addTearDown(v.dispose);
    v.set(0.1, const Offset(50, 50));
    expect((v.scale, v.offset), (0.5, Offset.zero));
    v.release(const Offset(0, -2000));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 200));
    final gliding = v.offset.dy;
    expect(gliding, lessThan(-100));
    await tester.pump(const Duration(seconds: 3));
    expect(v.offset.dy, inInclusiveRange(-1000, gliding));
    expect(v.hold(), isFalse, reason: 'it had stopped');

    v.release(const Offset(0, 2000));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 100));
    expect(v.hold(), isTrue);
    final held = v.offset;
    await tester.pump(const Duration(milliseconds: 300));
    expect(v.offset, held);
  });

  testWidgets(
    'on a paper canvas a finger scrolls down the pages only, not sideways; two fingers zoom out to 10 %',
    (tester) async {
      final s = await _open(tester);
      final v = s.viewport, scale = v.scale, start = v.offset;
      expect(
        scale,
        closeTo((_view.width - 2 * paperEdge) / 595, 1e-6),
        reason: 'opened across its first page',
      );

      // Sideways: the page fits across, it stays centred.
      await tester.dragFrom(_at(tester, s, 300, 400), const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(v.offset.dx, closeTo(start.dx, 0.01));

      // Up a long way: it stops with the last page's bottom at the view's bottom.
      for (var i = 0; i < 6; i++) {
        await tester.dragFrom(tester.getCenter(find.byType(CanvasBoard)), const Offset(0, -400));
        await tester.pumpAndSettle();
      }
      final bottom = _paper.frame.bottom * v.scale + v.offset.dy;
      expect(bottom, closeTo(s.boardSize.height - paperPadding, 1), reason: 'held at the last page');
      // Down a long way: back at the first page's top, where it opened.
      for (var i = 0; i < 6; i++) {
        await tester.dragFrom(tester.getCenter(find.byType(CanvasBoard)), const Offset(0, 400));
        await tester.pumpAndSettle();
      }
      expect(v.offset.dy, closeTo(start.dy, 0.01));

      // Two fingers pinched in: well past a page across, the pages a column at the top.
      final centre = tester.getCenter(find.byType(CanvasBoard));
      final a = await tester.startGesture(centre - const Offset(200, 0));
      final b = await tester.startGesture(centre + const Offset(200, 0));
      for (var i = 0; i < 10; i++) {
        await a.moveBy(const Offset(15, 0));
        await b.moveBy(const Offset(-15, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
      expect(v.scale, closeTo(scale / 4, 1e-3), reason: 'the fingers a quarter as far apart');
      final column = tester.getRect(find.byKey(const ValueKey('paper-page-0')));
      expect(column.center.dx, closeTo(centre.dx, 1), reason: 'centred across');
      v.zoomAround(const Offset(295, 600), 0.2);
      expect(v.scale, paperLeastZoom, reason: 'no further than 10 %');
      v.zoomAround(const Offset(295, 600), 30);
      expect(v.scale, closeTo(paperLeastZoom * 30, 1e-6), reason: 'zooming in is free');
    },
  );

  testWidgets('a fling glides on down the pages', (tester) async {
    final s = await _open(tester);
    final before = s.viewport.offset.dy;
    await tester.flingFrom(_at(tester, s, 300, 600), const Offset(0, -200), 3000);
    final released = s.viewport.offset.dy;
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 300));
    expect(released, lessThan(before));
    expect(s.viewport.offset.dy, lessThan(released - 50), reason: 'it went on after the finger');
    await tester.pumpAndSettle();
  });

  testWidgets('ink stays on the paper: cut at the page’s edge; all off the page, nothing', (tester) async {
    final s = await _open(tester);
    await tester.tap(find.byKey(const Key('canvas-tool-pen')));
    await tester.pump();

    Future<void> line(CanvasPoint from, CanvasPoint to) async {
      final g = await tester.createGesture(kind: PointerDeviceKind.mouse);
      final a = _at(tester, s, from.x, from.y), b = _at(tester, s, to.x, to.y);
      await g.down(a, timeStamp: Duration.zero);
      for (var i = 1; i <= 12; i++) {
        await g.moveTo(Offset.lerp(a, b, i / 12)!, timeStamp: Duration(milliseconds: 8 * i));
      }
      await g.up(timeStamp: const Duration(milliseconds: 120));
      await tester.pump();
    }

    // Down off the first page's bottom into the gap: cut at its edge.
    await line(const CanvasPoint(200, 760), const CanvasPoint(200, 856));
    final strokes = docOf(s).nodes.where((n) => n.isInk).expand((n) => n.ink!.strokes).toList();
    final placed = docOf(s).nodes.firstWhere((n) => n.isInk);
    final stroke = placed.ink!.placement(placed.frame).strokeToCanvas(strokes.single);
    expect(stroke.bounds!.bottom, lessThanOrEqualTo(842 + 3), reason: 'cut at the edge (its width over it)');
    expect(stroke.bounds!.top, lessThan(770));

    // All in the gap between the pages: nothing drawn.
    await line(const CanvasPoint(100, 848), const CanvasPoint(400, 860));
    expect(docOf(s).nodes.where((n) => n.isInk).expand((n) => n.ink!.strokes), hasLength(1));
    // Across the gap from page to page: a stroke on each, one undo step.
    await line(const CanvasPoint(300, 830), const CanvasPoint(300, 880));
    expect(docOf(s).nodes.where((n) => n.isInk).expand((n) => n.ink!.strokes), hasLength(3));
    s.widget.document.undo();
    expect(docOf(s).nodes.where((n) => n.isInk).expand((n) => n.ink!.strokes), hasLength(1));
    await tester.pump(const Duration(milliseconds: 300)); // forui's press timer
  });
}
