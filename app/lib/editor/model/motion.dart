import 'package:flutter/services.dart' show CharacterBoundary;
import 'package:flutter/widgets.dart' show TextDirection, TextPainter, TextPosition, TextSpan;

import 'editor_doc.dart';
import 'text_sel.dart';

// Caret motion by character, word and paragraph in note offsets (CodeMirror's cursor.ts, minus
// layout). Line prefixes are atomic: stepping past a line's content start lands on the previous
// line's content end.

/// One character as one sees it, forward or back: an emoji of several parts, a letter with its
/// accents (Flutter's [CharacterBoundary]). A grid table's cells are lines of their own
/// (internal EDITOR §6).
int charStep(EditorDoc doc, int offset, bool forward) {
  final (start, end) = doc.lineAround(offset);
  if (forward ? offset >= end : offset <= start) return doc.besideLine(offset, forward) ?? offset;
  final characters = CharacterBoundary(doc.text.substring(start, end));
  return forward
      ? start + (characters.getTrailingTextBoundaryAt(offset - start) ?? end - start)
      : start + (characters.getLeadingTextBoundaryAt(offset - start - 1) ?? 0);
}

/// Letters with their accents, digits and _; an apostrophe between letters is the word's ("don't").
final _word = RegExp(r"[\p{L}\p{N}\p{M}_]+(?:['’][\p{L}\p{N}\p{M}_]+)*", unicode: true);

/// Scripts written without spaces: where their words end is asked of the text engine.
final _unspaced = RegExp(
  r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Thai}\p{Script=Lao}\p{Script=Khmer}\p{Script=Myanmar}]',
  unicode: true,
);

/// The words of [line], in order.
Iterable<(int, int)> _wordsOf(String line) sync* {
  for (final m in _word.allMatches(line)) {
    final run = m[0]!;
    if (!_unspaced.hasMatch(run)) {
      yield (m.start, m.end);
      continue;
    }
    final painter = TextPainter(
      text: TextSpan(text: run),
      textDirection: TextDirection.ltr,
    )..layout();
    for (var at = 0; at < run.length;) {
      final end = painter.getWordBoundary(TextPosition(offset: at)).end;
      final next = end > at ? end : at + 1;
      yield (m.start + at, m.start + next);
      at = next;
    }
    painter.dispose();
  }
}

/// To the next word end (forward) or previous word start (back), within the line; at a line
/// edge, to the neighbouring line.
int wordStep(EditorDoc doc, int offset, bool forward) {
  final (start, end) = doc.lineAround(offset);
  if (forward ? offset >= end : offset <= start) return charStep(doc, offset, forward);
  final at = offset - start;
  var last = 0;
  for (final (from, to) in _wordsOf(doc.text.substring(start, end))) {
    if (forward && to > at) return start + to;
    if (!forward && from >= at) break;
    last = from;
  }
  return forward ? end : start + last;
}

/// The word around [offset] (a double tap's), or a caret when there is none.
TextSel wordAt(EditorDoc doc, int offset) {
  final (start, end) = doc.lineAround(offset);
  final at = offset - start;
  var found = TextSel.collapsed(offset);
  for (final (from, to) in _wordsOf(doc.text.substring(start, end))) {
    if (from > at) break;
    if (to >= at) found = TextSel(start + from, start + to);
  }
  return found;
}

/// The paragraph around [offset] (a triple click's): its line, one of a block of many (code).
TextSel paragraphAt(EditorDoc doc, int offset) {
  final (start, end) = doc.lineAround(offset);
  final text = doc.text;
  final before = offset > start ? text.lastIndexOf('\n', offset - 1) : -1;
  final after = text.indexOf('\n', offset);
  return TextSel(before < start ? start : before + 1, after < 0 || after > end ? end : after);
}

/// To the paragraph's end (forward) or start (back); there already, to the next one's.
int paragraphStep(EditorDoc doc, int offset, bool forward) {
  int edge(int at) => forward ? paragraphAt(doc, at).end : paragraphAt(doc, at).start;
  final here = edge(offset);
  return here != offset ? here : edge(charStep(doc, offset, forward));
}
