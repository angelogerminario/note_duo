// The board's corner and how it opens (CANVAS.md §3): the top left corner at a readable size, or
// all of it where that is readable; the map goes where it is tapped, Whole Board and the zoom
// pill's number show everything, − and + zoom; what hides them.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/board_map.dart';
import 'package:note_duo/canvas/board/board_views.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/ink/ink_tool.dart';
import 'package:note_duo/surface/zoom_pill.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';

Map<String, Object> _card(String id, int x, int y) => {
  'id': id,
  'type': 'text',
  'text': id,
  'x': x,
  'y': y,
  'width': 200,
  'height': 100,
};

String _board(List<Map<String, Object>> nodes) => jsonEncode({'nodes': nodes, 'edges': <Object>[]});

final _big = _board([_card('first', 0, 0), _card('far', 4000, 3000)]);

Future<CanvasBoardState> _open(WidgetTester tester, Size size) async {
  await pumpNoteDuo(
    tester,
    await hostWith({'B.canvas': _big, 'Idea.md': 'An idea'}),
    alphaOpen(),
    size: size,
  );
  tabsOf(tester).open(CanvasDestination(VaultPath('B.canvas')));
  await tester.pumpAndSettle();
  return tester.state<CanvasBoardState>(find.byType(CanvasBoard));
}

Rect _onScreen(WidgetTester tester, CanvasBoardState s, String id) {
  final f = s.widget.document.doc!.node(id)!.frame, v = s.viewport;
  final origin = tester.getTopLeft(find.byType(CanvasBoard));
  return Rect.fromPoints(
    origin + v.toScreen(Offset(f.left, f.top)),
    origin + v.toScreen(Offset(f.right, f.bottom)),
  );
}

const _phone = Size(402, 874), _wide = Size(1194, 834);
final _map = find.byKey(const Key('board-map'));

void main() {
  CanvasDoc doc(List<(double, double)> at) => CanvasDoc(
    nodes: [
      for (final (i, (x, y)) in at.indexed)
        CanvasNode(id: '$i', content: const TextContent('t'), frame: CanvasRect(x, y, 200, 100)),
    ],
  );
  const size = Size(400, 800), room = EdgeInsets.fromLTRB(16, 100, 16, 80);

  test('it opens whole where that is readable, else at its top left, never smaller', () {
    final small = openingView(doc([(0, 0), (300, 300)]), size, room)!;
    expect(small.scale, greaterThanOrEqualTo(openingZoom));
    expect(small.offset.dx, greaterThanOrEqualTo(16), reason: 'all of it');
    final big = openingView(doc([(0, 0), (4000, 3000)]), size, room)!;
    expect((big.scale, big.offset), (openingZoom, const Offset(16, 100)));
    expect(openingView(CanvasDoc(), size, room), isNull);
  });

  test('no card in the corner: it opens at the one nearest to it', () {
    final view = openingView(doc([(3000, 0), (0, 4000)]), size, room)!;
    expect(const Offset(3000, 0) * view.scale + view.offset, const Offset(16, 100));
  });

  test('a map shows all of the board, and a spot on it is a spot of the board', () {
    final fit = MapFit(const CanvasRect(-100, 50, 4000, 1000), BoardMap.size);
    expect((Offset.zero & BoardMap.size).contains(fit.toMap(const Offset(-100, 50))), isTrue);
    expect((Offset.zero & BoardMap.size).contains(fit.toMap(const Offset(3900, 1050))), isTrue);
    expect(
      (fit.toWorld(fit.toMap(const Offset(700, 300))) - const Offset(700, 300)).distance,
      lessThan(0.01),
    );
  });

  for (final (name, screen) in [('phone', _phone), ('wide window', _wide)]) {
    testWidgets('$name: the map goes there, Whole Board shows it all and the map leaves', (tester) async {
      final s = await _open(tester, screen);
      expect(s.viewport.scale, openingZoom);
      expect((Offset.zero & screen).contains(_onScreen(tester, s, 'first').center), isTrue);
      expect((Offset.zero & screen).overlaps(_onScreen(tester, s, 'far')), isFalse);
      final map = tester.getRect(_map), whole = tester.getRect(find.byKey(const Key('board-whole')));
      final bar = tester.getRect(find.byKey(const Key('canvas-tool-pen')));
      expect(whole.bottom <= bar.top || whole.left >= bar.right, isTrue, reason: 'clear of the toolbar');

      await tester.tapAt(
        map.topLeft +
            MapFit(s.widget.document.doc!.contentBounds!, BoardMap.size).toMap(const Offset(4100, 3050)),
      );
      await tester.pumpAndSettle();
      expect(s.viewport.scale, openingZoom, reason: 'at the same zoom');
      expect((Offset.zero & screen).contains(_onScreen(tester, s, 'far').center), isTrue);
      expect(s.board.selection.isEmpty, isTrue, reason: 'the board under it took no tap');

      await tester.tap(find.byKey(const Key('board-whole')));
      await tester.pumpAndSettle();
      for (final id in ['first', 'far']) {
        expect((Offset.zero & screen).contains(_onScreen(tester, s, id).center), isTrue, reason: id);
      }
      expect(_map.hitTestable(), findsNothing);
      await closeApp(tester);
    });
  }

  testWidgets('the zoom pill: − and + zoom, the number shows it all; none on a phone', (tester) async {
    final s = await _open(tester, _wide);
    final value = find.byKey(const Key('zoom-value'));
    expect(tester.widget<Text>(value).data, '60 %');
    await tester.tap(find.byKey(const Key('zoom-in')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(value).data, '75 %');
    await tester.tap(find.byKey(const Key('zoom-out')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(value).data, '60 %');
    await tester.tap(find.byKey(const Key('zoom-fit')));
    await tester.pumpAndSettle();
    expect(s.viewport.scale, lessThan(openingZoom));
    expect((Offset.zero & _wide).contains(_onScreen(tester, s, 'far').center), isTrue);
    await closeApp(tester);
  });

  testWidgets('a phone has no zoom pill', (tester) async {
    await _open(tester, _phone);
    expect(find.byType(ZoomPill), findsNothing);
    await closeApp(tester);
  });

  testWidgets('no map while a tool draws, or on a board all in view', (tester) async {
    final s = await _open(tester, _phone);
    expect(_map.hitTestable(), findsOneWidget);
    s.commands.selectTool(CanvasTool.pen);
    await tester.pumpAndSettle();
    expect(_map.hitTestable(), findsNothing);
    s.commands.selectTool(CanvasTool.select);
    await tester.pumpAndSettle();
    expect(_map.hitTestable(), findsOneWidget);
    await closeApp(tester);
  });
}
