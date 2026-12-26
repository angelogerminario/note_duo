// The canvas toolbar on any edge: the nearest edge and a docked bar's middle; the ⚙ puts it on a
// side, upright, its menus and the pen's panel opening inward; dragged, it follows the finger,
// turns upright near a side, springs onto the nearest edge, and the edge is kept on this device. In
// a wide window: a phone's bar stays put.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/surface/toolbar_edge.dart';

import 'board_bar_test.dart' show openMap;

final _bar = find.byKey(const Key('canvas-toolbar'));

/// A wide window: a phone's bar has a place of its own and no ⚙ (internal 1187,
/// `phone_toolbar_test.dart`).
const _wide = Size(900, 1200);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700)); // the morph, the spring
}

String? _kept(WidgetTester tester) =>
    ProviderScope.containerOf(
          tester.element(find.byType(CanvasBoard)),
        ).read(devicePreferencesProvider).value?.json['canvas.toolbarEdge']
        as String?;

/// The board's free room: under a phone's bar at the top (internal 1047) it starts below it.
Rect _board(WidgetTester tester) {
  final board = find.byType(CanvasBoard);
  final top = MediaQuery.paddingOf(tester.element(board)).top;
  final rect = tester.getRect(board);
  return Rect.fromLTRB(rect.left, rect.top + top, rect.right, rect.bottom);
}

Future<void> _pick(WidgetTester tester, ToolbarEdge edge) async {
  await tester.tap(find.byKey(const Key('canvas-settings')));
  await _settle(tester);
  await tester.tap(find.byKey(const Key('canvas-toolbar-position')));
  await _settle(tester);
  await tester.tap(find.byKey(Key('canvas-toolbar-${edge.name}')));
  await _settle(tester);
}

void main() {
  test('the nearest edge; a docked bar’s middle', () {
    const size = Size(400, 800);
    expect(nearestEdge(const Offset(200, 790), size), ToolbarEdge.bottom);
    expect(nearestEdge(const Offset(200, 10), size), ToolbarEdge.top);
    expect(nearestEdge(const Offset(20, 400), size), ToolbarEdge.left);
    expect(nearestEdge(const Offset(390, 400), size), ToolbarEdge.right);
    const room = Rect.fromLTWH(16, 16, 368, 768);
    expect(dockedCenter(ToolbarEdge.bottom, room), const Offset(200, 760));
    expect(dockedCenter(ToolbarEdge.left, room), const Offset(40, 400));
    expect(ToolbarEdge.of(null), ToolbarEdge.bottom);
    expect(ToolbarEdge.of('right').axis, Axis.vertical);
  });

  testWidgets('the ⚙ puts the bar on the left, upright; its menus open to its right', (tester) async {
    await openMap(tester, size: _wide);
    expect(tester.getSize(_bar).width, greaterThan(tester.getSize(_bar).height), reason: 'across at first');
    await _pick(tester, ToolbarEdge.left);
    final bar = tester.getRect(_bar);
    expect(bar.height, greaterThan(bar.width), reason: 'upright');
    expect(bar.left - _board(tester).left, closeTo(16, 1), reason: 'on the left edge');
    expect(_kept(tester), 'left');

    await tester.tap(find.byKey(const Key('canvas-settings')));
    await _settle(tester);
    final menu = tester.getRect(find.byKey(const Key('canvas-settings-menu')));
    expect(menu.left - bar.right, closeTo(8, 1), reason: 'beside the bar, inward');
    await tester.tapAt(_board(tester).center); // closes the menu
    await _settle(tester);
  });

  testWidgets('on the right, the pen’s panel opens on its left', (tester) async {
    await openMap(tester, size: _wide);
    await _pick(tester, ToolbarEdge.right);
    final bar = tester.getRect(_bar);
    expect(_board(tester).right - bar.right, closeTo(16, 1));
    await tester.tap(find.byKey(const Key('canvas-tool-pen')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('canvas-tool-pen')));
    await _settle(tester);
    final panel = tester.getRect(find.byKey(const Key('canvas-ink-panel')));
    expect(panel.right, lessThan(bar.left), reason: 'inward');
  });

  testWidgets('dragged near a side it turns upright; let go, it springs onto that edge, kept', (
    tester,
  ) async {
    await openMap(tester, size: _wide);
    final board = _board(tester);
    final start = tester.getCenter(find.byKey(const Key('canvas-tool-select')));
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(0, -30));
    await tester.pump();
    await gesture.moveTo(Offset(board.right - 40, board.center.dy));
    await tester.pump();
    await _settle(tester);
    final dragged = tester.getRect(_bar);
    expect(dragged.height, greaterThan(dragged.width), reason: 'upright near the right side');
    await gesture.moveTo(Offset(board.right - 60, board.center.dy + 40));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final gliding = tester.getRect(_bar);
    await tester.pumpAndSettle();
    final docked = tester.getRect(_bar);
    expect(board.right - docked.right, closeTo(16, 1), reason: 'on the right edge');
    expect(docked.center.dy, closeTo(board.center.dy, 30), reason: 'in the middle of it');
    expect((gliding.center - docked.center).distance, greaterThan(2), reason: 'it springs there');
    expect(_kept(tester), 'right');
  });

  testWidgets('a small drag back to the bottom keeps it there; a tap on a button still works', (
    tester,
  ) async {
    final s = await openMap(tester, size: _wide);
    final before = tester.getRect(_bar);
    await tester.drag(find.byKey(const Key('canvas-tool-select')), const Offset(30, -40));
    await tester.pumpAndSettle();
    expect(tester.getRect(_bar).center.dx, closeTo(before.center.dx, 1), reason: 'back to the bottom');
    expect(tester.getRect(_bar).bottom, closeTo(before.bottom, 1));
    await tester.tap(find.byKey(const Key('canvas-tool-eraser')));
    await _settle(tester);
    expect(s.board.tool.name, 'eraser');
  });

  testWidgets('dragged past the board’s top, the bar stays on the board; it lands at the top', (
    tester,
  ) async {
    await openMap(tester, size: _wide);
    final board = _board(tester);
    final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('canvas-tool-select'))));
    await gesture.moveBy(const Offset(0, -30));
    await tester.pump();
    await gesture.moveTo(Offset(board.center.dx, board.top - 40));
    await tester.pump();
    await _settle(tester);
    expect(tester.getRect(_bar).top, greaterThanOrEqualTo(board.top + 15), reason: 'not over the header');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(_bar).top - board.top, closeTo(16, 1));
    expect(_kept(tester), 'top');
  });
}
