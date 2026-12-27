// Files and text dropped on a canvas become cards where they are let go.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/board_adds.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../platform/external_drop_test.dart' show dragAt, filesDrop, sendDrop;
import '../shell/support.dart';
import 'canvas_board_test.dart' show canvas, text;

void main() {
  Future<CanvasBoardState> open(WidgetTester tester) async {
    final files = {
      'Trips/Board.canvas': canvas([text('a', 'Hello', 0, 0)]),
      'Plan.md': 'x',
    };
    await pumpNoteDuo(tester, await hostWith(files), alphaOpen(), size: const Size(1100, 900));
    tabsOf(tester).open(CanvasDestination(VaultPath('Trips/Board.canvas')));
    await tester.pumpAndSettle();
    return tester.state(find.byType(CanvasBoard));
  }

  testWidgets('files become cards side by side at the point, one undo step, selected', (tester) async {
    final board = await open(tester);
    final rect = tester.getRect(find.byType(CanvasBoard));
    final at = rect.center + const Offset(60, 40);
    expect(await sendDrop(tester, 'over', dragAt(at, files: 2)), isTrue);
    expect(find.text('Add 2 files to this canvas'), findsOneWidget);
    expect(board.dropOutlines, hasLength(2));

    await sendDrop(tester, 'drop', filesDrop(at, ['Cat.png', 'Data.zip']));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(board.dropOutlines, isEmpty);
    final cards = [
      for (final n in board.document.doc!.nodes)
        if (n.content case FileContent(:final path)) (path: path, frame: n.frame),
    ];
    expect(cards.map((c) => c.path), ['Trips/attachments/Cat.png', 'Trips/attachments/Data.zip']);
    final under = board.viewport.toWorld(at - rect.topLeft);
    expect((cards.first.frame.left + cards.last.frame.right) / 2, moreOrLessEquals(under.dx, epsilon: 2));
    expect(cards.last.frame.left, greaterThan(cards.first.frame.right));
    expect(board.board.selection.nodes, hasLength(2));
    board.document.undo();
    expect(board.document.doc!.nodes, hasLength(1));
    await tester.pump(const Duration(seconds: 6));
    await closeApp(tester);
  });

  testWidgets('text becomes a card; a folder is refused', (tester) async {
    final board = await open(tester);
    final at = tester.getCenter(find.byType(CanvasBoard));
    expect(await sendDrop(tester, 'over', dragAt(at, files: 0, folders: 1)), isFalse);
    await sendDrop(tester, 'drop', {'x': at.dx, 'y': at.dy, 'text': 'From elsewhere'});
    await tester.pumpAndSettle();
    expect(board.document.doc!.nodes.last.text, 'From elsewhere');
    await closeApp(tester);
  });

  test('many cards spread around the point without touching', () {
    final boxes = fileCardBoxes(const CanvasPoint(100, 50), 7);
    for (final (i, a) in boxes.indexed) {
      for (final b in boxes.skip(i + 1)) {
        expect(a.right <= b.left || b.right <= a.left || a.bottom <= b.top || b.bottom <= a.top, isTrue);
      }
    }
    expect(fileCardBoxes(const CanvasPoint(0, 0), 0), isEmpty);
  });
}
