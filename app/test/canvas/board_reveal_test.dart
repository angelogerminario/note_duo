// Typing in a card on the board: the board glides so the caret stays above the keyboard and the
// editor's toolbar, animated; it zooms in only when the card's text is tiny on the screen, and
// then only to a readable size (not to 100 % as before); a hand on the board stops the glide.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/canvas/board/board_reveal.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/editor.dart';

import '../shell/support.dart';
import 'card_editing_view_test.dart' show keyboard, openPlan;

const _view = Rect.fromLTWH(0, 0, 400, 600);
const _at = (scale: 1.0, offset: Offset.zero);

/// The caret of the card being edited, on the screen.
Rect _caret(WidgetTester tester) {
  final editor = tester.state<NoteEditorState>(find.byType(NoteEditor));
  return editor.caretRect(editor.doc.selection.head)!;
}

/// The keyboard's and the toolbar's top: the caret must stay above it.
double _covered(WidgetTester tester) =>
    tester.view.physicalSize.height / tester.view.devicePixelRatio -
    toolbarCover(tester.element(find.byType(CanvasBoard)));

double _body(WidgetTester tester) => tester.element(find.byType(CanvasBoard)).tokens.editor.body.fontSize!;

/// Starts typing in the plan's card, with the board at [scale] and [offset], and raises a
/// 300-point keyboard.
Future<CanvasBoardState> _type(WidgetTester tester, double scale, Offset offset) async {
  final s = await openPlan(tester);
  s.viewport.set(scale, offset);
  await tester.pump();
  s.edit('a');
  await tester.pump();
  await tester.pump();
  keyboard(tester, 300);
  await tester.pump();
  return s;
}

void main() {
  group('revealTarget', () {
    test('a caret in view: the board stays', () {
      expect(revealTarget(_at, const Rect.fromLTWH(100, 200, 2, 20), _view), _at);
    });

    test('a caret under the keyboard: the board moves up just enough', () {
      final to = revealTarget(_at, const Rect.fromLTWH(100, 700, 2, 20), _view);
      expect(to.scale, 1);
      expect(to.offset, Offset(0, 600 - revealMargin.bottom - 720));
    });

    test('a card that fits across stays whole; a wide one keeps the caret in', () {
      const caret = Rect.fromLTWH(390, 200, 2, 20); // past the margin on the right
      final fits = revealTarget(_at, caret, _view, card: const Rect.fromLTWH(300, 180, 200, 100));
      expect(fits.offset.dx, 400 - revealMargin.right - 500);
      final wide = revealTarget(_at, caret, _view, card: const Rect.fromLTWH(-200, 180, 900, 100));
      expect(wide.offset.dx, 400 - revealMargin.right - 392);
    });

    test('tiny text zooms in around the caret to a readable size, no more', () {
      const caret = Rect.fromLTWH(100, 200, 1, 8);
      final to = revealTarget((scale: 0.4, offset: Offset.zero), caret, _view, textSize: 16);
      expect(to.scale, moreOrLessEquals(readableText / 16));
      // The caret's middle stays where it was (it fits in view).
      final world = (caret.center - Offset.zero) / 0.4;
      expect(world * to.scale + to.offset, offsetMoreOrLessEquals(caret.center));
      final readable = revealTarget((scale: 0.6, offset: Offset.zero), caret, _view, textSize: 16);
      expect(readable.scale, 0.6, reason: '9.6 points: not tiny');
    });
  });

  testWidgets('a card under the keyboard glides up, animated, without zooming', (tester) async {
    final s = await _type(tester, 1, const Offset(60, 1000));
    final start = s.viewport.offset;
    // The glide may start a frame after the keyboard's (a phone's page rebuilds under its bar).
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final mid = s.viewport.offset;
    await tester.pumpAndSettle();
    final end = s.viewport.offset;
    expect(end.dy, lessThan(start.dy), reason: 'the board moved up');
    expect(mid.dy, lessThan(start.dy));
    expect(mid.dy, greaterThan(end.dy), reason: 'on its way, not a jump');
    expect(s.viewport.scale, 1);
    expect(_caret(tester).bottom, lessThanOrEqualTo(_covered(tester) - revealMargin.bottom + 0.5));
    expect(
      _caret(tester).bottom,
      greaterThan(_covered(tester) - revealMargin.bottom - 2),
      reason: 'just enough',
    );
    await closeApp(tester);
  });

  testWidgets('tiny text zooms in to a readable size; readable text doesn’t', (tester) async {
    var s = await _type(tester, 0.3, const Offset(60, 200));
    await tester.pumpAndSettle();
    final body = _body(tester);
    expect(s.viewport.scale, moreOrLessEquals(readableText / body, epsilon: 1e-3));
    expect(_caret(tester).bottom, lessThan(_covered(tester)));
    await closeApp(tester);

    s = await _type(tester, 10 / body, const Offset(60, 200));
    await tester.pumpAndSettle();
    expect(s.viewport.scale, moreOrLessEquals(10 / body), reason: '10 points on the screen');
    await closeApp(tester);
  });

  testWidgets('a hand on the board stops the glide', (tester) async {
    final s = await _type(tester, 1, const Offset(60, 1000));
    await tester.pump(const Duration(milliseconds: 30));
    s.viewport.set(0.5, const Offset(5, 5)); // a pinch
    await tester.pumpAndSettle();
    expect((s.viewport.scale, s.viewport.offset), (0.5, const Offset(5, 5)));
    expect(s.glide.moving, isFalse);
    await closeApp(tester);
  });
}
