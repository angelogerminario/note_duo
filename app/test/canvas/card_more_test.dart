// A text card with more text than room (CANVAS.md §3): it fades at its foot and has More, which
// shows all of it over the cards under it, and Less takes that back: the file isn't touched;
// a card whose text fits has neither; what hides More. The board still takes a
// drag started on it.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/canvas/cards/card_text.dart';
import 'package:note_duo/ink/ink_tool.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';

Map<String, Object> _card(String id, String text, int x) => {
  'id': id,
  'type': 'text',
  'text': text,
  'x': x,
  'y': 0,
  'width': 200,
  'height': 120,
};

final _text = List.generate(12, (i) => 'Line $i').join('\n\n');

Future<CanvasBoardState> _open(WidgetTester tester) async {
  final board = jsonEncode({
    'nodes': [
        _card('long', _text, 0),
        _card('short', 'One line', 240),
        {..._card('under', 'Below it', 0), 'y': 160},
      ],
  });
  await pumpNoteDuo(tester, await hostWith({'B.canvas': board}), alphaOpen());
  tabsOf(tester).open(CanvasDestination(VaultPath('B.canvas')));
  await tester.pumpAndSettle();
  final s = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
  s.viewport.set(1, const Offset(50, 200));
  await tester.pumpAndSettle();
  return s;
}

final _more = find.byKey(const ValueKey('more-long'));

RenderCardText _render(WidgetTester tester, String id) => tester.renderObject(
  find.descendant(
    of: find.byWidgetPredicate((w) => w is CardText && w.id == id),
    matching: find.byWidgetPredicate((w) => w is SingleChildRenderObjectWidget && '$w'.startsWith('_Fading')),
  ),
);

void main() {
  Size shown(WidgetTester tester, String id) => _render(tester, id).size;

  testWidgets('More shows all the text and Less takes it back: the file is not touched', (tester) async {
    final s = await _open(tester);
    final before = s.widget.document.doc!;
    expect((_render(tester, 'long').isCut, _render(tester, 'short').isCut), (true, false));
    expect(_more, findsOneWidget);
    expect(find.byKey(const ValueKey('more-short')), findsNothing);
    final small = shown(tester, 'long');

    await tester.tapAt(tester.getCenter(_more));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(shown(tester, 'long').height, greaterThan(250));
    expect(_render(tester, 'long').isCut, isFalse, reason: 'all of its text');
    expect(find.text('Less'), findsOneWidget);
    expect(s.widget.document.doc, same(before), reason: 'the canvas is as it was');
    expect(s.widget.document.canUndo, isFalse);
    expect(s.board.selection.isEmpty, isTrue, reason: 'the tap was More’s');

    await tester.tapAt(tester.getCenter(_more));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(shown(tester, 'long'), small);
    expect(find.text('More'), findsOneWidget);
    expect(s.widget.document.doc, same(before));
    await closeApp(tester);
  });

  testWidgets('a card showing all its text is over the others: a tap there is its own, no resize handles', (
    tester,
  ) async {
    final s = await _open(tester);
    final under = s.viewport.toScreen(const Offset(100, 200));
    final origin = tester.getTopLeft(find.byType(CanvasBoard));
    await tester.tapAt(origin + under);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(s.board.selection.nodes, {'under'});

    await tester.tapAt(tester.getCenter(_more));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    await tester.tapAt(origin + under);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(s.board.selection.nodes, {'long'});

    // Where its own corner is: a drag moves the card, it doesn't resize it.
    final corner = s.viewport.toScreen(const Offset(195, 118));
    await tester.dragFrom(origin + corner, const Offset(40, 40));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    final frame = s.widget.document.doc!.node('long')!.frame;
    expect((frame.width, frame.height), (200.0, 120.0));
    expect(frame.left, greaterThan(0));
    expect(shown(tester, 'long').height, greaterThan(250), reason: 'still open');
    await closeApp(tester);
  });

  testWidgets('no More while a tool draws or on a card small on the screen; a drag on it is the board’s', (
    tester,
  ) async {
    final s = await _open(tester);
    final before = s.viewport.offset;
    await tester.dragFrom(tester.getCenter(_more), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(s.viewport.offset, isNot(before));
    expect(s.widget.document.doc!.node('long')!.frame.height, 120);
    s.commands.selectTool(CanvasTool.pen);
    await tester.pumpAndSettle();
    expect(_more, findsNothing);
    s.commands.selectTool(CanvasTool.select);
    s.viewport.set(0.3, const Offset(50, 200));
    await tester.pumpAndSettle();
    expect(_more, findsNothing);
    await closeApp(tester);
  });
}
