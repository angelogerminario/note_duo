// Editing on the board, on a fake vault: tap and long-press select, a card drags with
// snapping and is saved, a corner resizes, a mouse drag on the background selects what it
// touches, Delete and ⌘Z, the header's undo.
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Key, MediaQuery;
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';

final path = VaultPath('Plan.canvas');

Map<String, Object?> card(String id, double x, double y) => {
  'id': id,
  'type': 'text',
  'text': 'Card $id',
  'x': x,
  'y': y,
  'width': 240,
  'height': 100,
};

final plan = jsonEncode({
  'nodes': [card('a', 0, 0), card('b', 300, 200)],
  'edges': <Object>[],
});

/// The board, at 100 % with canvas (0, 0) 100 points in from its free room's top left.
Future<CanvasBoardState> openPlan(WidgetTester tester) async {
  await pumpNoteDuo(tester, await hostWith({'Plan.canvas': plan}), alphaOpen());
  tabsOf(tester).open(CanvasDestination(path));
  await tester.pumpAndSettle();
  final state = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
  state.viewport.set(1, origin(tester));
  await tester.pump();
  return state;
}

/// Where the board shows canvas (0, 0): 100 points in from the top left of its free room,
/// below a phone's bar at the top (internal 1047).
Offset origin(WidgetTester tester) =>
    Offset(100, 100 + MediaQuery.paddingOf(tester.element(find.byType(CanvasBoard))).top);

/// Where canvas point [x], [y] is on the screen.
Offset at(WidgetTester tester, double x, double y) =>
    tester.getTopLeft(find.byType(CanvasBoard)) + origin(tester) + Offset(x, y);

CanvasRect frameOf(WidgetTester tester, String id) =>
    tester.state<CanvasBoardState>(find.byType(CanvasBoard)).widget.document.doc!.node(id)!.frame;

Future<CanvasDoc> saved(WidgetTester tester) async =>
    CanvasDoc.decode(await sessionOf(tester).vault.readText(path));

Future<void> shortcut(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool meta = false,
  bool shift = false,
}) async {
  if (meta) await simulateKeyDownEvent(LogicalKeyboardKey.metaLeft);
  if (shift) await simulateKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await simulateKeyDownEvent(key);
  await simulateKeyUpEvent(key);
  if (shift) await simulateKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  if (meta) await simulateKeyUpEvent(LogicalKeyboardKey.metaLeft);
  await tester.pump();
}

void main() {
  testWidgets('a tap selects, the background clears; delete, then undo from the toolbar', (tester) async {
    final board = (await openPlan(tester)).board;
    await tester.tapAt(at(tester, 20, 20));
    await tester.pump();
    expect(board.selection.nodes, {'a'});
    expect(find.byKey(const Key('canvas-selection-bar')), findsOneWidget);

    await tester.tapAt(at(tester, 270, 150));
    await tester.pump();
    expect(board.selection.isEmpty, isTrue);
    await tester.pump(const Duration(milliseconds: 600)); // the tools morph back
    expect(find.byKey(const Key('canvas-selection-bar')), findsNothing);

    await tester.tapAt(at(tester, 320, 220));
    await tester.pump();
    await tester.tap(find.byKey(const Key('canvas-delete')));
    await tester.pump(const Duration(seconds: 1));
    expect((await saved(tester)).node('b'), isNull, reason: 'deleted and saved');
    expect(board.selection.isEmpty, isTrue);
    await tester.pump(const Duration(milliseconds: 600)); // the tools morph back

    // A phone's Undo is the toolbar's (internal 1187); a wider window's, the header's.
    await tester.tap(find.byKey(const Key('canvas-undo')));
    await tester.pump(const Duration(seconds: 1));
    expect((await saved(tester)).node('b'), isNotNull);
    await closeApp(tester);
  });

  testWidgets('a card drags, snapping to another’s edge, and is saved when it ends', (tester) async {
    await openPlan(tester);
    await tester.tapAt(at(tester, 20, 20)); // a finger moves a card once a tap selected it
    await tester.pump();
    final gesture = await tester.startGesture(at(tester, 20, 20));
    for (var i = 1; i <= 4; i++) {
      await gesture.moveBy(const Offset(75.5, 1));
      await tester.pump();
    }
    expect(frameOf(tester, 'a').left, 300, reason: '302 snaps to b’s left edge');
    expect(frameOf(tester, 'a').top, 0, reason: 'and 4 to the grid');
    await tester.pump(const Duration(seconds: 1));
    expect((await saved(tester)).node('a')!.frame.left, 0, reason: 'not saved during the drag');
    await gesture.up();
    await tester.pump(const Duration(seconds: 1));
    expect((await saved(tester)).node('a')!.frame.left, 300);
    await closeApp(tester);
  });

  testWidgets('a finger on a card not selected pans; selected, it moves; a mouse moves it at once', (
    tester,
  ) async {
    final state = await openPlan(tester);
    await tester.dragFrom(at(tester, 20, 20), const Offset(60, 40));
    await tester.pump();
    expect(frameOf(tester, 'a').left, 0, reason: 'the card stays');
    expect(state.viewport.offset, origin(tester) + const Offset(60, 40), reason: 'the board panned');
    expect(state.board.selection.isEmpty, isTrue, reason: 'nothing selected');

    state.viewport.set(1, origin(tester));
    await tester.pump();
    await tester.tapAt(at(tester, 20, 20));
    await tester.pump();
    expect(state.board.selection.nodes, {'a'});
    await tester.dragFrom(at(tester, 20, 20), const Offset(60, 40));
    await tester.pump();
    expect((frameOf(tester, 'a').left, frameOf(tester, 'a').top), (60.0, 40.0));
    expect(state.viewport.offset, origin(tester));

    // Another card, not selected: the finger pans, and a still finger's tap selects it.
    await tester.dragFrom(at(tester, 320, 220), const Offset(-40, 0));
    await tester.pump();
    expect(frameOf(tester, 'b').left, 300);
    expect(state.board.selection.nodes, {'a'});

    state.viewport.set(1, origin(tester));
    await tester.pump();
    final mouse = await tester.startGesture(at(tester, 320, 220), kind: PointerDeviceKind.mouse);
    await mouse.moveBy(const Offset(20, 0));
    await mouse.moveBy(const Offset(20, 0));
    await mouse.up();
    await tester.pump();
    expect(frameOf(tester, 'b').left, 340, reason: 'a mouse drags a card not selected');
    expect(state.board.selection.nodes, {'b'});
    await closeApp(tester);
  });

  testWidgets('a finger drags a selected group from a card inside it', (tester) async {
    final grouped = jsonEncode({
      'nodes': [
        {'id': 'g', 'type': 'group', 'x': -40, 'y': -40, 'width': 640, 'height': 400, 'label': 'Plans'},
        card('a', 0, 0),
        card('b', 300, 200),
      ],
      'edges': <Object>[],
    });
    await pumpNoteDuo(tester, await hostWith({'Plan.canvas': grouped}), alphaOpen());
    tabsOf(tester).open(CanvasDestination(path));
    await tester.pumpAndSettle();
    final state = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
    state.viewport.set(1, origin(tester));
    await tester.pump();
    state.board.selectNode('g', extending: false);
    await tester.pump();

    await tester.dragFrom(at(tester, 20, 20), const Offset(60, 40));
    await tester.pump();
    expect((frameOf(tester, 'g').left, frameOf(tester, 'g').top), (20.0, 0.0));
    expect(
      (frameOf(tester, 'a').left, frameOf(tester, 'b').left),
      (60.0, 360.0),
      reason: 'its cards with it',
    );
    expect(state.board.selection.nodes, {'g'}, reason: 'the group stays the selection');
    await closeApp(tester);
  });

  testWidgets('the corner handle of the one selected card resizes it', (tester) async {
    await openPlan(tester);
    await tester.tapAt(at(tester, 20, 20));
    await tester.pump();
    await tester.dragFrom(at(tester, 240, 100), const Offset(60, 60));
    await tester.pump();
    final frame = frameOf(tester, 'a');
    expect((frame.left, frame.top, frame.width, frame.height), (0.0, 0.0, 300.0, 160.0));

    await tester.dragFrom(at(tester, 300, 160), const Offset(-290, -150));
    await tester.pump();
    final small = frameOf(tester, 'a');
    expect(
      (small.width, small.height),
      (CanvasMetrics.minimumCardSize.width, CanvasMetrics.minimumCardSize.height),
    );
    await closeApp(tester);
  });

  testWidgets('a mouse drag on the background selects; Delete, ⌘Z, ⇧⌘Z', (tester) async {
    final state = await openPlan(tester);
    final mouse = await tester.startGesture(at(tester, -40, -40), kind: PointerDeviceKind.mouse);
    await mouse.moveTo(at(tester, 200, 50));
    await tester.pump();
    expect(state.board.marquee, isNotNull);
    expect(state.board.selection.nodes, {'a'});
    await mouse.moveTo(at(tester, 560, 320));
    await tester.pump();
    expect(state.board.selection.nodes, {'a', 'b'});
    await mouse.up();
    await tester.pump();
    expect(state.board.marquee, isNull);
    expect(state.viewport.offset, origin(tester), reason: 'a mouse drag doesn’t pan');

    await shortcut(tester, LogicalKeyboardKey.backspace);
    expect(state.widget.document.doc!.nodes, isEmpty);
    await shortcut(tester, LogicalKeyboardKey.keyZ, meta: true);
    expect(state.widget.document.doc!.nodes, hasLength(2));
    await shortcut(tester, LogicalKeyboardKey.keyZ, meta: true, shift: true);
    expect(state.widget.document.doc!.nodes, isEmpty);
    await closeApp(tester);
  });

  testWidgets('a long press adds a card to the selection; on the background it starts a rectangle', (
    tester,
  ) async {
    final state = await openPlan(tester);
    await tester.tapAt(at(tester, 20, 20));
    await tester.longPressAt(at(tester, 320, 220));
    await tester.pump();
    expect(state.board.selection.nodes, {'a', 'b'});

    await tester.tapAt(at(tester, 270, 150));
    final finger = await tester.startGesture(at(tester, -40, -40));
    await tester.pump(const Duration(milliseconds: 600));
    await finger.moveTo(at(tester, 260, 120));
    await tester.pump();
    await finger.up();
    expect(state.board.selection.nodes, {'a'});
    expect(state.viewport.offset, origin(tester));
    await closeApp(tester);
  });
}
