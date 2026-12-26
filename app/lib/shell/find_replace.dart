import 'dart:math' as math;

import '../editor/document/note_document.dart';
import '../editor/model/find_matches.dart';
import '../editor/model/keyboard_rules.dart';
import '../editor/model/text_sel.dart';
import '../workspace/workspace.dart';

/// Puts [replacement] in place of the match [find] shows and shows the next one; an undo step.
void replaceMatch(PageFind find, NoteDocument document, String replacement) {
  final matches = findInNote(document.doc, find.query);
  if (find.current < 0 || find.current >= matches.length) return;
  final (start, end) = matches[find.current];
  final after = start + replacement.length;
  if (document.apply(DocEdit(start, end, replacement, TextSel.collapsed(after))) == null) {
    return find.next(); // the same words: only on to the next
  }
  // The next one after it, not one in what was just put there.
  final left = findInNote(document.doc, find.query);
  find.goTo(math.max(0, left.indexWhere((m) => m.$1 >= after)));
}

/// Puts [replacement] in place of every match, as one undo step; how many there were.
int replaceMatches(PageFind find, NoteDocument document, String replacement) {
  final matches = findInNote(document.doc, find.query);
  if (matches.isEmpty) return 0;
  final text = document.doc.text, from = matches.first.$1, to = matches.last.$2;
  final out = StringBuffer();
  var at = from;
  for (final (start, end) in matches) {
    out
      ..write(text.substring(at, start))
      ..write(replacement);
    at = end;
  }
  final change = document.apply(DocEdit(from, to, out.toString(), TextSel.collapsed(from + out.length)));
  return change == null ? 0 : matches.length;
}
