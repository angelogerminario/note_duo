import '../blocks/source_block.dart';
import '../chars.dart';
import '../metadata/extract.dart' show calloutTitle;
import '../source_range.dart';
import 'edit_result.dart';
import 'edit_source.dart';

// An element's own menu (its ⋯): a callout, a code block, a formula, a line's embed, given the
// block at the selection's start. Unlike the block commands, which take a run of quoted lines
// whole, these act on that element alone: a callout inside another, or right under one.

/// The lines of the element at [offset]: a callout header's with its body, else its block's.
/// Null on an empty line.
(int, int)? _linesAt(EditSource src, int offset) {
  final b = src.blockAtLine(src.line(offset));
  final block = src.blocks[b];
  final (first, last) = src.blockLineSpan(b);
  if (block.kind == BlockKind.blank) return null;
  if (block.kind != BlockKind.calloutHeader) return (first, last);
  final level = block.quoteLevel;
  var end = last;
  for (var i = b + 1; i < src.blocks.length; i++) {
    final next = src.blocks[i];
    if (next.quoteLevel < level || next.kind == BlockKind.calloutHeader && next.quoteLevel == level) break;
    end = src.blockLineSpan(i).$2;
  }
  return (first, end);
}

/// Takes the element away and keeps its text: a callout one quote level off, its header become
/// its title (gone without one); a closed fence's two lines. Null for anything else.
EditResult? unwrapElement(EditSource src, SourceRange sel) {
  final block = src.blockAt(sel.start);
  if (block.kind == BlockKind.calloutHeader) return _unwrapCallout(src, sel);
  final fence = src.fenceAt(sel.start);
  if (fence == null) return null;
  final (first, last, closed) = fence;
  // `$$ … $$` on one line has no lines of its own to take.
  if (!closed || last == first) return null;
  final start = src.lineRange(first).start, close = src.lineRange(last);
  if (last == first + 1) return _result([TextEdit(SourceRange(start, close.end), '')], sel);
  return _result([
    TextEdit(SourceRange(start, src.lineRange(first + 1).start), ''),
    TextEdit(SourceRange(src.lineRange(last - 1).end, close.end), ''),
  ], sel);
}

EditResult _unwrapCallout(EditSource src, SourceRange sel) {
  final (first, last) = _linesAt(src, sel.start)!;
  final header = src.blockOfLine(first), level = header.quoteLevel;
  final line = src.lineRange(first);
  final marker = _marker(src, first, level)!;
  final title = calloutTitle(src.text, line.start + header.prefixLength, line.start + header.contentEnd);
  // Right under other quoted lines of its level it would read on as theirs: an empty line first.
  final joined = first > 0 && !src.isBlank(first - 1) && src.blockOfLine(first - 1).quoteLevel >= level;
  final kept = src.text.substring(line.start, marker.start), outer = kept.trimRight();
  final edits = <TextEdit>[
    if (!title.isEmpty)
      TextEdit(SourceRange(line.start, title.start), joined ? '$outer\n$kept' : kept)
    else if (joined)
      TextEdit(line, outer)
    else
      TextEdit(SourceRange(line.start, first < last ? src.lineRange(first + 1).start : line.end), ''),
    for (var l = first + 1; l <= last; l++)
      if (_marker(src, l, level) case final m?) TextEdit(m, ''),
  ];
  return _result(edits, sel);
}

/// The [level]th `>` of line [l] with the space after it; null when it has fewer.
SourceRange? _marker(EditSource src, int l, int level) {
  final r = src.lineRange(l);
  var i = skipSpaces(src.text, r.start, r.end);
  for (var at = 1; i < r.end && src.unit(i) == gt; at++) {
    final end = i + 1 < r.end && src.unit(i + 1) == space ? i + 2 : i + 1;
    if (at == level) return SourceRange(i, end);
    i = end;
  }
  return null;
}

/// Takes the element away with its text, and one of the empty lines left on both sides of it.
EditResult? removeElement(EditSource src, SourceRange sel) {
  final lines = _linesAt(src, sel.start);
  if (lines == null) return null;
  final (first, last) = lines;
  bool empty(int l) => src.lineText(l).replaceAll('>', '').trim().isEmpty;
  var next = last + 1;
  if (first == 0 || empty(first - 1)) {
    while (next < src.lineCount - 1 && empty(next)) {
      next++;
    }
  }
  final start = src.lineRange(first).start;
  final range = next < src.lineCount
      ? SourceRange(start, src.lineRange(next).start)
      : SourceRange(first > 0 ? src.lineRange(first - 1).end : start, src.length);
  return _result([TextEdit(range, '')], sel);
}

/// Changes the type in `[!type]` of the callout whose header is at the selection.
EditResult? setCalloutType(String type, EditSource src, SourceRange sel) {
  final l = src.line(sel.start);
  if (src.blockOfLine(l).kind != BlockKind.calloutHeader) return null;
  final line = src.lineText(l), at = src.lineRange(l).start;
  final open = line.indexOf('[!');
  final close = line.indexOf(']', open + 2);
  return _result([TextEdit(SourceRange(at + open + 2, at + close), type)], sel);
}

/// [edits] (in order), the selection staying on its text.
EditResult _result(List<TextEdit> edits, SourceRange sel) {
  int moved(int o) {
    var by = 0;
    for (final e in edits) {
      if (e.range.end <= o) {
        by += e.replacement.length - e.range.length;
      } else if (e.range.start < o) {
        by -= o - e.range.start;
      }
    }
    return o + by;
  }

  return EditResult(edits, SourceRange(moved(sel.start), moved(sel.end)));
}
