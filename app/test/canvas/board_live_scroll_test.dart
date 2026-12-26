// Scrolling over a live card is the card's: the wheel and the trackpad over a selected card's
// body leave the board where it is, and pan it elsewhere. A live web card's outline and
// selection ring are drawn in pieces, so on macOS nothing is drawn over its page and the page
// keeps its own pointer (internal 1159; the native side is tried by hand).
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/canvas/cards/outline_pieces.dart';
import 'package:note_duo/editor/editor.dart';

import '../shell/support.dart';
import 'board_cards_test.dart' show at, openCards, select;

void main() {
  testWidgets('the wheel over a live card’s body leaves the board; elsewhere it pans', (tester) async {
    final s = await openCards(tester);
    await select(tester, 100, 60);
    expect(find.byType(NoteEditor), findsOneWidget, reason: 'live');
    final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(at(tester, 100, 60));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 40)));
    await tester.pump();
    expect(s.viewport.offset, const Offset(100, 100), reason: 'over the live card: the card’s');

    mouse.hover(at(tester, 100, 320));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 40)));
    await tester.pump();
    expect(s.viewport.offset, const Offset(100, 60), reason: 'over the board: it pans');
    await closeApp(tester);
  });

  testWidgets('a trackpad scroll over a live card’s body leaves the board; elsewhere it pans', (
    tester,
  ) async {
    final s = await openCards(tester);
    await select(tester, 100, 60);
    Future<void> swipe(Offset where) async {
      final pad = TestPointer(2, PointerDeviceKind.trackpad);
      await tester.sendEventToBinding(pad.panZoomStart(where));
      await tester.sendEventToBinding(pad.panZoomUpdate(where, pan: const Offset(0, -40)));
      await tester.sendEventToBinding(pad.panZoomEnd());
      await tester.pump();
    }

    await swipe(at(tester, 100, 60));
    expect(s.viewport.offset, const Offset(100, 100), reason: 'over the live card: the card’s');
    expect(find.byType(NoteEditor), findsOneWidget, reason: 'still live');

    await swipe(at(tester, 100, 320));
    expect(s.viewport.offset, isNot(const Offset(100, 100)), reason: 'over the board: it pans');
    await closeApp(tester);
  });

  testWidgets('a live web card’s outline is drawn in pieces; on the board it is one shape', (tester) async {
    await openCards(tester);
    expect(find.byKey(const ValueKey('card-outline-pieces')), findsNothing, reason: 'not selected');
    await select(tester, 360, 60);
    expect(find.byKey(const ValueKey('card-outline-pieces')), findsOneWidget, reason: 'live');
    await closeApp(tester);
  });

  test('an outline in pieces: none reaches the middle, together they go round it', () {
    final r = RRect.fromRectAndRadius(const Rect.fromLTWH(10, 20, 200, 100), const Radius.circular(8));
    final pieces = outlinePieces(r);
    expect(pieces, hasLength(8), reason: 'four sides and four corners');
    final middle = r.outerRect.deflate(r.tlRadiusX + 2);
    for (final piece in pieces) {
      expect(piece.getBounds().inflate(1).overlaps(middle), isFalse, reason: '${piece.getBounds()}');
    }
    final all = pieces.map((p) => p.getBounds()).reduce((a, b) => a.expandToInclude(b));
    for (final (got, want) in [(all.left, 10.0), (all.top, 20.0), (all.right, 210.0), (all.bottom, 120.0)]) {
      expect(got, closeTo(want, 0.01));
    }
    expect(outlinePieces(RRect.fromRectXY(r.outerRect, 0, 0)), hasLength(4), reason: 'square: no corners');
  });
}
