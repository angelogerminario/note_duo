// The boxes behind inline marks (a tag's pill, code's and a key's outline, a highlight): the room
// inside them is no part of the source, so the caret, the selection and taps stay right around it.
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/model/editor_doc.dart';
import 'package:note_duo/editor/model/editor_link.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/block_display.dart';
import 'package:note_duo/editor/view/editor_styles.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:obsidian_md/obsidian_md.dart';

import 'support.dart';

BlockDisplay _display(WidgetTester t, String text, {bool active = false}) => blockDisplay(
  EditorBlock(0, splitBlocks(text).first, 0),
  const TextStyle(fontSize: 16),
  EditorStyles.of(t.element(find.byType(NoteEditor))),
  active: active,
);

RenderParagraph _line(WidgetTester t, String word) =>
    t.renderObject(find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains(word)).first);

void main() {
  editorTest('a mark’s room maps to the place it stands at, in both looks', 'x\n', (t, h) async {
    for (final active in [false, true]) {
      for (final text in ['a `co` b', '`co`', 'a #tag, b', '#tag', 'a <kbd>K</kbd> b', '==h `c` #t==']) {
        final d = _display(t, text, active: active);
        final length = d.span.toPlainText().length;
        var last = 0;
        for (var f = 0; f <= text.length; f++) {
          final at = d.toDisplay(f);
          expect(at, inInclusiveRange(last, length), reason: '$text: the caret only goes forward');
          last = at;
          if (active) expect(d.toField(at), f, reason: '$text: every place of the source is its own');
        }
        expect(last, length, reason: '$text: the end is the end');
        for (var x = 0; x <= length; x++) {
          expect(d.toField(x), inInclusiveRange(0, text.length));
        }
      }
    }
    // The box is the whole mark's, with its room; the caret stands outside it at its ends.
    final d = _display(t, 'a #tag b');
    final m = d.marks.single;
    expect(m.mark, TextMark.tag);
    expect((d.toDisplay(2), d.toDisplay(6)), (m.from, m.to));
    expect(d.span.toPlainText().substring(m.from, m.to), '\u00A0#tag\u00A0');
    expect(
      [for (final m in _display(t, '==a `b`== <mark>c</mark>').marks) m.mark],
      [TextMark.code, TextMark.highlight, TextMark.highlight],
    );
  });

  const note = 'Take `code` and #tag now\n\nEnd\n';
  final links = FakeLinks();
  editorTest(
    'the caret moves through a line with marks; a pill’s whole box opens its tag',
    note,
    links: links,
    (t, h) async {
      final e = h.editor;
      await caretAt(t, e, 0);
      var x = double.negativeInfinity;
      for (var o = 0; o <= note.indexOf('\n'); o++) {
        e.select(TextSel.collapsed(o));
        await t.pump();
        final caret = e.caretRect(o)!;
        expect(caret.left, greaterThan(x), reason: 'offset $o is right of the one before');
        expect(caret.height, greaterThan(10), reason: 'offset $o: a whole caret');
        x = caret.left;
        expect(e.offsetAtGlobal(caret.center), inInclusiveRange(o - 1, o));
      }

      await caretAt(t, e, note.indexOf('End'));
      final p = _line(t, 'Take');
      final m = _display(t, 'Take `code` and #tag now').marks.last;
      final box = p.getBoxesForSelection(TextSelection(baseOffset: m.from, extentOffset: m.to));
      final left = box.first.toRect(), right = box.last.toRect();
      for (final at in [left.centerLeft + const Offset(2, 0), right.centerRight - const Offset(2, 0)]) {
        await t.tapAt(p.localToGlobal(at));
        await t.pump();
      }
      expect(links.opened.map((o) => o.$1), [const TagLinkTarget('tag'), const TagLinkTarget('tag')]);
      expect(h.document.doc.text, note);
    },
  );

  editorTest('boxes on neighbouring lines don’t touch', '`one`\n`two`\n\nEnd\n', (t, h) async {
    Rect box(String word) {
      final p = _line(t, word);
      final mark = _display(t, '`$word`').marks.single;
      final r = RenderMarkedText.boxesOf(p, mark).single;
      return MatrixUtils.transformRect(p.getTransformTo(null), r);
    }

    expect(box('one').bottom, lessThan(box('two').top));
  });
}
