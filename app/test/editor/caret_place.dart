// The caret as it is drawn on the page, for the tests on its place and height.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart' show Motion;
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/caret_layer.dart';

import 'support.dart';

/// The layer that draws the caret.
RenderCaretLayer caretLayer(WidgetTester t) => t.renderObject<RenderCaretLayer>(find.byType(CaretLayer));

/// The caret's rect on the screen as it was painted last (blinked off too); null: none is shown.
Rect? caretNow(WidgetTester t) {
  final layer = caretLayer(t), rect = layer.drawn;
  return rect == null ? null : MatrixUtils.transformRect(layer.getTransformTo(null), rect);
}

/// The caret's rect on the screen once it stands still.
Future<Rect> drawnCaret(WidgetTester t) async {
  await t.pump(Motion.caret + const Duration(milliseconds: 20));
  return caretNow(t)!;
}

/// [actual] is where [expected] is, as high (to a rounded pixel).
void expectSameCaret(Rect actual, Rect expected, String reason) {
  for (final (what, a, b) in [
    ('left', actual.left, expected.left),
    ('top', actual.top, expected.top),
    ('height', actual.height, expected.height),
  ]) {
    expect(a, moreOrLessEquals(b, epsilon: 0.6), reason: '$reason: $what ($actual, expected $expected)');
  }
}

/// The note with the caret, as `text|text` (the last `|` is the caret).
(String, int) marked(String note) {
  final at = note.lastIndexOf('|');
  return (note.replaceRange(at, at + 1, ''), at);
}

/// The caret where it is now stays as it is once a letter is typed, measured before that letter and
/// after another one, then taken back.
Future<void> expectCaretKeepsWithALetter(WidgetTester t, EditorHarness h, String reason) async {
  final e = h.editor, empty = await drawnCaret(t);
  await typeKeys(t, e, 'x');
  final typed = await drawnCaret(t), at = e.doc.selection.head;
  expect(typed.height, moreOrLessEquals(empty.height, epsilon: 0.6), reason: '$reason: after the letter');
  e.select(TextSel.collapsed(at - 1));
  await t.pump();
  expectSameCaret(empty, await drawnCaret(t), '$reason: before the letter');
  e.select(TextSel.collapsed(at));
  await t.pump();
}
