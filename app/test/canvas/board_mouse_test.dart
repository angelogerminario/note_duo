// The mouse's conventions on the board (CANVAS.md §3 "Mouse / trackpad"), on a fake vault:
// Space held + drag pans (with Select or a pen), ⌥-drag moves copies, the wheel pans with any
// tool, a right click on a drawing selects it.
import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/ink/ink_tool.dart';

import 'board_bar_test.dart' show at, docOf, key, openMap;
import 'board_ink_test.dart' show drawings, stroke;

/// A mouse drag from canvas point ([x], [y]) by [by] screen points.
Future<void> mouseDrag(WidgetTester tester, double x, double y, Offset by) async {
  final g = await tester.createGesture(kind: PointerDeviceKind.mouse);
  final from = at(tester, x, y);
  await g.down(from);
  for (var i = 1; i <= 10; i++) {
    await g.moveTo(from + by * (i / 10), timeStamp: Duration(milliseconds: 8 * i));
  }
  await g.up(timeStamp: const Duration(milliseconds: 100));
  await tester.pump();
}

void main() {
  testWidgets('Space held: a mouse drag pans, with Select or the pen', (tester) async {
    final s = await openMap(tester);
    final frame = docOf(s).node('a')!.frame;
    await simulateKeyDownEvent(LogicalKeyboardKey.space);
    await mouseDrag(tester, 50, 40, const Offset(60, 30));
    expect(s.viewport.offset, const Offset(160, 130));
    expect(docOf(s).node('a')!.frame, frame); // the card didn't move

    s.commands.selectTool(CanvasTool.pen);
    await tester.pump();
    await mouseDrag(tester, 0, 150, const Offset(-60, -30));
    expect(s.viewport.offset, const Offset(100, 100));
    expect(drawings(s), isEmpty);
    await simulateKeyUpEvent(LogicalKeyboardKey.space);
  });

  testWidgets('⌥-drag leaves the card and moves a copy, one undo step', (tester) async {
    final s = await openMap(tester);
    final count = docOf(s).nodes.length;
    await simulateKeyDownEvent(LogicalKeyboardKey.altLeft);
    await mouseDrag(tester, 50, 40, const Offset(100, 300));
    await simulateKeyUpEvent(LogicalKeyboardKey.altLeft);
    final doc = docOf(s);
    expect(doc.nodes, hasLength(count + 1));
    expect(doc.node('a')!.frame.left, 0);
    final copy = doc.node(s.board.selection.nodes.single)!;
    expect(copy.text, 'a');
    expect(copy.frame.left, closeTo(100, 8));
    expect(copy.frame.top, closeTo(300, 8));

    await key(LogicalKeyboardKey.keyZ, meta: true);
    await tester.pump();
    expect(docOf(s).nodes, hasLength(count));
  });

  testWidgets('the wheel pans with a pen picked; a right click selects a drawing', (tester) async {
    final s = await openMap(tester);
    await tester.tap(find.byKey(const Key('canvas-tool-pen')));
    await tester.pump();
    final pointer = TestPointer(1, PointerDeviceKind.mouse)..hover(at(tester, 300, 300));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 40)));
    await tester.pump();
    expect(s.viewport.offset, const Offset(100, 60));

    s.viewport.set(1, const Offset(100, 100));
    await stroke(tester, 0, 150);
    s.commands.selectTool(CanvasTool.select);
    await tester.pump();
    final right = await tester.createGesture(kind: PointerDeviceKind.mouse, buttons: kSecondaryButton);
    await right.down(at(tester, 60, 150));
    await right.up();
    await tester.pump();
    expect(s.board.selection.nodes, {drawings(s).single.id});
    await tester.pump(const Duration(milliseconds: 300)); // forui's press timer
  });
}
