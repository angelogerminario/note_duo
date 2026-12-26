// Raised text and footnotes: a mark shows its number, a tap its text; the caret, the selection and
// taps stay right around small text drawn over or under its line.
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/text_sel.dart';

import 'support.dart';

RenderParagraph _line(WidgetTester t, String word) =>
    t.renderObject(find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains(word)).first);

/// Taps the character [i] of the line holding [word].
Future<void> _tapAt(WidgetTester t, String word, int i) async {
  final p = _line(t, word);
  final box = p.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1)).first;
  await t.tapAt(p.localToGlobal(box.toRect().center));
  await t.pumpAndSettle();
}

void main() {
  const note = 'One[^b] two^[in *here*] end\n\n| a[^b] |\n| --- |\n| c |\n\nLast\n\n[^b]: The **bold** one\n';
  final links = FakeLinks();

  editorTest('footnotes are numbered marks; a tap shows the text, Edit goes to it', note, links: links, (
    t,
    h,
  ) async {
    final e = h.editor;
    await caretAt(t, e, note.indexOf('Last'));
    expect(_line(t, 'One').text.toPlainText(), 'One1 two2 end');
    expect(_line(t, 'a1').text.toPlainText(), 'a1', reason: 'in a table’s cell too');
    expect(find.text('1.'), findsOneWidget, reason: 'the definition has its number');

    await _tapAt(t, 'One', 3);
    expect(find.byKey(const Key('footnote')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('footnote')),
        matching: find.text('The bold one', findRichText: true),
      ),
      findsOneWidget,
    );
    await t.tap(find.text('Edit Footnote'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('footnote')), findsNothing);
    expect(e.doc.selection, TextSel.collapsed(note.indexOf('one\n', 60) + 3));

    await _tapAt(t, 'One', 'One1 two'.length);
    expect(find.text('in here', findRichText: true), findsOneWidget);
    await t.tap(find.text('Edit Footnote'));
    await t.pumpAndSettle();
    expect(e.doc.selection, TextSel.collapsed(note.indexOf('in *here*')));
    expect(_line(t, 'One').text.toPlainText(), startsWith('One[^b] two^[in *here*]'), reason: 'its source');

    await _tapAt(t, 'a1', 1);
    expect(find.byKey(const Key('footnote')), findsOneWidget);
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    expect(links.opened, isEmpty);
    expect(e.doc.text, note);
  });

  const water = 'H<sub>2</sub>O x<sup>2</sup> a[^1] z\n\nEnd\n';
  editorTest('the caret and taps around raised and lowered text; the line keeps its height', water, (
    t,
    h,
  ) async {
    final e = h.editor;
    await caretAt(t, e, water.indexOf('End'));
    final p = _line(t, 'H2O');
    expect(p.text.toPlainText(), 'H2O x2 a1 z');
    expect(p.size.height, _line(t, 'End').size.height);
    // Each place between the letters: a tap there puts the caret there.
    for (final (shown, source) in [(0, 'H<'), (2, 'O x'), (4, 'x<'), (6, ' a['), (10, 'z\n')]) {
      final at = e.offsetAtGlobal(
        p.localToGlobal(
          p.getOffsetForCaret(TextPosition(offset: shown), Rect.zero) + Offset(1, p.size.height / 2),
        ),
      )!;
      final want = water.indexOf(source);
      // Hidden markers stand where the letters beside them do.
      expect(water.substring(at < want ? at : want, at < want ? want : at), matches(r'^(</?\w+>)*$'));
    }
    var x = double.negativeInfinity;
    for (var o = 0; o < water.indexOf('\n'); o++) {
      final caret = e.caretRect(o)!;
      expect(caret.left, greaterThanOrEqualTo(x), reason: 'offset $o');
      x = caret.left;
    }
    // A selection of the raised 2 covers it, no more.
    final two = water.indexOf('2</sup>');
    final from = e.caretRect(two)!, to = e.caretRect(two + 1)!;
    expect(to.left - from.left, inInclusiveRange(1, 20));
    expect(from.top, moreOrLessEquals(to.top, epsilon: 12));
  });

  editorTest('a mark without a definition says so', 'a[^x]\n\nEnd\n', links: links, (t, h) async {
    await caretAt(t, h.editor, 8);
    await _tapAt(t, 'a1', 1);
    expect(find.textContaining('has no text yet'), findsOneWidget);
    expect(find.text('Edit Footnote'), findsNothing);
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
  });
}
