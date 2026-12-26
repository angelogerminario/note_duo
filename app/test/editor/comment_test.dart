// A whole comment (`%% … %%`): one quiet line away from the caret, its source with the caret in it.
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

RenderParagraph _line(WidgetTester t, String word) =>
    t.renderObject(find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains(word)).first);

void main() {
  final long = List.filled(40, 'word').join(' ');
  final note = 'Top\n\n%%\n  First part\n\n$long\n%%\n\n%% short %%\n\n%%%%\n\n%% a %% told\n\nEnd\n';

  editorTest('a comment is one line of its words; a tap opens it at the word', note, (t, h) async {
    final e = h.editor;
    await caretAt(t, e, note.indexOf('End'));
    final p = _line(t, 'First part');
    expect(p.text.toPlainText(), 'First part $long');
    expect(p.size.height, lessThan(_line(t, 'End').size.height * 1.5), reason: 'cut at one line');
    expect(p.didExceedMaxLines, isTrue);
    expect(_line(t, 'short').text.toPlainText(), 'short');
    expect(find.text('Empty comment', findRichText: true), findsOneWidget);

    expect(_line(t, 'told').text.toPlainText(), '%% a %% told', reason: 'not only a comment');

    // Before "part": the caret goes there, the comment's source shows.
    final at = p.getOffsetForCaret(const TextPosition(offset: 6), Rect.zero);
    await t.tapAt(p.localToGlobal(at + Offset(1, p.size.height / 2)));
    await t.pumpAndSettle();
    expect(e.doc.selection.head, note.indexOf('part'));
    expect(_line(t, 'First part').text.toPlainText(), startsWith('%%\n  First part\n'));
    await typeKeys(t, e, 'x');
    expect(e.doc.text, note.replaceFirst('part', 'xpart'));
  });
}
