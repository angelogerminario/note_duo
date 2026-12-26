import '../blocks/source_block.dart';
import '../source_range.dart';
import 'edit_command.dart';
import 'edit_result.dart';
import 'edit_source.dart';
import 'line_prefix.dart';
import 'line_rewriter.dart';

// Return, Tab and Shift-Tab.

EditResult? insertNewline(EditSource src, SourceRange sel, EditorSettings settings) {
  if (sel.length > 0) return null;
  final caret = sel.start;
  final l = src.line(caret);
  final lr = src.lineRange(l);
  final line = src.lineText(l);
  final p = LinePrefix.parse(line);

  final fence = src.fenceAt(caret);
  if (fence != null) return _newlineInFence(fence, p, src, caret, l);
  if (src.blockOfLine(l).kind == BlockKind.frontmatter) return null;

  if (p.isListItem) {
    if (caret < lr.start + p.length) return null;
    if (p.content(line).trim().isEmpty) {
      // Empty item: outdent a nested one, end the list at the top level.
      if (p.nestingWidth > 0) return shiftLists(src, sel, settings, outdent: true);
      final keep = '${p.indent}${p.quote}';
      return EditResult.replacing(lr, keep, SourceRange.at(lr.start + keep.length));
    }
    final insert = '\n${p.nest}${p.nextMarkerText}${p.task != null ? '[ ] ' : ''}';
    final edits = [TextEdit(SourceRange.at(caret), insert)];
    final marker = p.marker!;
    if (marker.isOrdered) edits.addAll(_renumberSiblings(l, marker.number! + 2, p, src));
    return EditResult(edits, SourceRange.at(caret + insert.length));
  }

  if (p.quote.isNotEmpty) {
    if (p.content(line).trim().isEmpty) {
      // An empty quote line ends one quote level (and a callout).
      final kept = '${p.indent}${'> ' * (p.quoteLevels - 1)}';
      return EditResult.replacing(lr, kept, SourceRange.at(lr.start + kept.length));
    }
    final quote = p.quote.endsWith(' ') ? p.quote : '${p.quote} ';
    final insert = '\n${p.indent}$quote';
    return EditResult.replacing(SourceRange.at(caret), insert, SourceRange.at(caret + insert.length));
  }
  return null;
}

EditResult? _newlineInFence((int, int, bool) fence, LinePrefix p, EditSource src, int caret, int l) {
  final (open, close, closed) = fence;
  final pre = '${p.indent}${p.quote}';
  if (l == open) {
    if (!closed && caret == src.lineRange(l).end) {
      // An opening fence was typed: add the closing fence, caret inside.
      final after = p.content(src.lineText(l));
      final fenceChar = after.isEmpty ? '`' : after[0];
      var n = 0;
      while (n < after.length && after[n] == fenceChar) {
        n++;
      }
      final insert = '\n$pre\n$pre${after.substring(0, n)}';
      return EditResult.replacing(SourceRange.at(caret), insert, SourceRange.at(caret + 1 + pre.length));
    }
    return null;
  }
  if (closed && l == close) return null;
  final insert = '\n${p.nest}';
  return EditResult.replacing(SourceRange.at(caret), insert, SourceRange.at(caret + insert.length));
}

/// Number edits for ordered siblings after line [l] (same nesting), continuing from [n].
List<TextEdit> _renumberSiblings(int l, int n, LinePrefix p, EditSource src) {
  final edits = <TextEdit>[];
  var next = n;
  for (var j = l + 1; j < src.lineCount; j++) {
    if (src.isBlank(j)) continue;
    final q = LinePrefix.parse(src.lineText(j));
    if (q.quoteLevels != p.quoteLevels) break;
    if (q.nestingWidth > p.nestingWidth) continue;
    final m = q.marker;
    if (q.nestingWidth != p.nestingWidth || m == null || !m.isOrdered) break;
    if (m.number != next) {
      final at = src.lineRange(j).start + q.nest.length;
      edits.add(TextEdit(SourceRange(at, at + m.number.toString().length), '$next'));
    }
    next++;
  }
  return edits;
}

/// Tab / Shift-Tab on list items; children of the last selected item move with it.
EditResult? shiftLists(EditSource src, SourceRange sel, EditorSettings settings, {required bool outdent}) {
  final (first, spanLast) = src.lineSpan(sel);
  final firstP = LinePrefix.parse(src.lineText(first));
  if (!firstP.isListItem) return null;

  var last = spanLast;
  final baseWidth = LinePrefix.parse(src.lineText(last)).nestingWidth;
  var j = last + 1;
  while (j < src.lineCount) {
    var k = j;
    while (k < src.lineCount && src.isBlank(k)) {
      k++;
    }
    if (k >= src.lineCount) break;
    final q = LinePrefix.parse(src.lineText(k));
    if (q.quoteLevels != firstP.quoteLevels || q.nestingWidth <= baseWidth) break;
    last = k;
    j = k + 1;
  }

  final (lo, hi) = listRegion(src, first, last);
  final rw = LineRewriter(src, lo, hi);
  for (var l = first; l <= last; l++) {
    final idx = l - lo;
    final line = rw.newLines[idx];
    if (isBlankLine(line)) continue;
    final q = LinePrefix.parse(line);
    if (!q.isListItem && l <= spanLast) continue;
    final at = q.nestingInsertOffset;
    if (outdent) {
      final removable = _removableIndent(line, at, settings);
      if (removable == 0) {
        if (l == first) return null;
        continue;
      }
      rw.newLines[idx] = line.replaceRange(at, at + removable, '');
    } else {
      var shifted = line.replaceRange(at, at, settings.indentUnit);
      // An ordered item that becomes the first of a new nested list restarts at 1.
      final sp = LinePrefix.parse(shifted);
      final m = sp.marker;
      if (m != null && m.isOrdered && m.number != 1 && idx > 0) {
        var prevWidth = 0;
        for (var k = idx - 1; k >= 0; k--) {
          if (!isBlankLine(rw.newLines[k])) {
            prevWidth = LinePrefix.parse(rw.newLines[k]).nestingWidth;
            break;
          }
        }
        if (prevWidth < sp.nestingWidth) {
          final numAt = sp.nest.length;
          shifted = shifted.replaceRange(numAt, numAt + m.number.toString().length, '1');
        }
      }
      rw.newLines[idx] = shifted;
    }
  }
  if (!rw.changed) return null;
  renumberOrderedLists(rw.newLines);
  return rw.result(sel);
}

int _removableIndent(String line, int offset, EditorSettings settings) {
  if (offset >= line.length) return 0;
  if (line[offset] == '\t') return 1;
  var n = 0;
  while (offset + n < line.length && line[offset + n] == ' ' && n < settings.indentSpaces) {
    n++;
  }
  return n;
}

/// The run of list lines around `first…last` (for renumbering).
(int, int) listRegion(EditSource src, int first, int last) {
  bool inList(int i) {
    if (src.isBlank(i)) return false;
    final q = LinePrefix.parse(src.lineText(i));
    return q.isListItem || q.nestingWidth > 0;
  }

  var lo = first, hi = last;
  while (lo > 0 && inList(lo - 1)) {
    lo--;
  }
  while (hi + 1 < src.lineCount && inList(hi + 1)) {
    hi++;
  }
  return (lo, hi);
}
