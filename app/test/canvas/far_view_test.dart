// Zoomed out, names in place of the cards (CANVAS.md §3): the full cards aren't built, a tap
// still selects, zooming in brings them back a few a frame; what a card is called; a big board.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/canvas/board/far_layer.dart';
import 'package:note_duo/canvas/cards/canvas_card.dart';
import 'package:note_duo/canvas/cards/card_strip.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';

Map<String, Object> _node(String id, int x, int y, [Map<String, Object>? more]) => {
  'id': id,
  'type': 'text',
  'text': '# Card $id\nSome text',
  'x': x,
  'y': y,
  'width': 200,
  'height': 120,
  ...?more,
};

Future<CanvasBoardState> _open(WidgetTester tester, List<Map<String, Object>> nodes) async {
  await pumpNoteDuo(
    tester,
    await hostWith({
      'B.canvas': jsonEncode({'nodes': nodes}),
      'Idea.md': 'An idea',
    }),
    alphaOpen(),
  );
  tabsOf(tester).open(CanvasDestination(VaultPath('B.canvas')));
  await tester.pumpAndSettle();
  return tester.state<CanvasBoardState>(find.byType(CanvasBoard));
}

final _cards = find.byType(CanvasCard);
final _far = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is FarLayer);

void main() {
  test('one fades into the other between two zooms', () {
    expect((FarView.at(1), FarView.at(FarView.cardsFrom)), (0.0, 0.0));
    expect((FarView.at(FarView.namesUpTo), FarView.at(0.05)), (1.0, 1.0));
    expect(FarView.at(0.35), inExclusiveRange(0, 1));
  });

  test('a card is called by its first line without its syntax, its file or its site', () {
    String name(CanvasContent c) =>
        FarView.nameOf(CanvasNode(id: 'x', content: c, frame: const CanvasRect(0, 0, 200, 100)));
    expect(name(const TextContent('\n\n## The **big** plan ##\nmore')), 'The big plan');
    expect(name(const TextContent('- [ ] buy [[Milk|oat milk]]')), 'buy oat milk');
    expect(name(const TextContent('---\n\nAfter a rule')), 'After a rule');
    expect(name(const TextContent('')), '');
    expect(name(const FileContent('A/Idea.md')), 'Idea');
    expect(name(const LinkContent('https://obsidian.md/help')), 'obsidian.md');
  });

  test('a name is laid out for its card: smaller lines when narrow, none without room', () {
    final names = FarNames();
    addTearDown(names.dispose);
    CanvasNode n(String id, String text) =>
        CanvasNode(id: id, content: TextContent(text), frame: const CanvasRect(0, 0, 200, 100));
    const style = TextStyle();
    final a = n('a', 'Some words here');
    final text = names.layOut(a, const Size(120, 40), style)!;
    expect(text.width, lessThanOrEqualTo(120));
    expect(names.layOut(a, const Size(122, 41), style), same(text), reason: 'kept through a small zoom');
    final narrow = names.layOut(n('c', 'Wonderful'), const Size(100, 60), style)!;
    expect(narrow.computeLineMetrics(), hasLength(1), reason: 'smaller, not a word cut in two');
    expect(names.layOut(a, const Size(120, 8), style), isNull);
    expect(names.layOut(a, const Size(16, 40), style), isNull);
    expect(names.layOut(n('b', ''), const Size(120, 40), style), isNull);
  });

  testWidgets(
    'from far the cards give way to names; a tap selects, a strip’s ↗ is gone; back, they are there',
    (tester) async {
      final s = await _open(tester, [
        _node('a', 0, 0),
        _node('n', 300, 0, {'type': 'file', 'file': 'Idea.md'}),
        _node('g', -40, -40, {'type': 'group', 'label': 'Plans', 'width': 600, 'height': 300}),
      ]);
      s.viewport.set(1, const Offset(50, 200));
      await tester.pumpAndSettle();
      expect(_cards, findsNWidgets(2));
      expect(_far, findsNothing);
      s.viewport.set(0.2, const Offset(50, 200));
      await tester.pumpAndSettle();
      expect(_cards, findsNothing);
      expect(find.byKey(const ValueKey('strip-g')), findsNothing);
      expect(_far, findsNWidgets(2), reason: 'the groups’ and the cards’');

      // The note card's top right corner, where its ↗ is when it is near.
      final frame = s.widget.document.doc!.node('n')!.frame;
      final open = StripGeometry.openButton(s.widget.document.doc!.node('n')!, 0.2)!;
      final at = s.viewport.toScreen(Offset(open.left + open.width / 2, frame.top + open.height / 2));
      await tester.tapAt(tester.getTopLeft(find.byType(CanvasBoard)) + at);
      await tester.pumpAndSettle();
      expect(workspaceOf(tester).current, CanvasDestination(VaultPath('B.canvas')));
      expect(s.board.selection.nodes, {'n'});
      expect(_cards, findsNothing, reason: 'selected, it is still a name');
      s.board.selection = s.board.selection.on(CanvasDoc());

      s.viewport.set(1, const Offset(50, 200));
      await tester.pumpAndSettle();
      expect(_cards, findsNWidgets(2));
      expect(_far, findsNothing);
      await closeApp(tester);
    },
  );

  testWidgets('a picture stays a picture', (tester) async {
    final s = await _open(tester, [
      _node('p', 0, 0, {'type': 'file', 'file': 'Duo.png'}),
      _node('a', 300, 0),
    ]);
    s.viewport.set(0.2, const Offset(50, 200));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('p')), findsOneWidget);
    expect(find.byKey(const ValueKey('a')), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a big board comes back from far a few cards a frame, all of them in the end', (tester) async {
    final s = await _open(tester, [
      for (var i = 0; i < 100; i++) _node('c$i', i % 10 * 120, i ~/ 10 * 130, {'width': 100}),
    ]);
    s.viewport.set(0.1, const Offset(50, 200));
    await tester.pumpAndSettle();
    expect(_cards, findsNothing);
    s.viewport.set(0.45, const Offset(20, 100));
    await tester.pump();
    final first = _cards.evaluate().length;
    expect(first, inExclusiveRange(0, 40), reason: 'some, not all at once');
    expect(_far, findsOneWidget, reason: 'the names of the others stay');
    await tester.pumpAndSettle();
    expect(_cards, findsNWidgets(100));
    expect(_far, findsNothing);
    await closeApp(tester);
  });
}
