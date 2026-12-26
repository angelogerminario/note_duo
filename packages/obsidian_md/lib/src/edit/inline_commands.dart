import '../chars.dart';
import '../inline/inline_node.dart';
import '../source_range.dart';
import 'edit_command.dart';
import 'edit_result.dart';
import 'edit_source.dart';
import 'line_prefix.dart';

/// Bold, italic… on the selection: unwraps when it is already formatted that way. Nothing in a
/// code block, whose markers would be its text; one among the lines selected is left as it is.
EditResult? toggleInline(InlineStyle style, EditSource src, SourceRange sel) {
  if (src.isVerbatim(sel.start) && src.isVerbatim(sel.end)) return null;
  // A second tap right after the first (`**‸**`, nothing typed yet) takes the pair away.
  final pair = emptyPairAt(src.text, sel, style);
  if (pair != null) return EditResult.replacing(pair, '', SourceRange.at(pair.start));
  final node = enclosingInline(src, sel, (k) => k == style.kind);
  if (node != null) return _unwrap(node, src, sel);
  final open = style.open, close = style.close;
  if (sel.length == 0) {
    return EditResult.replacing(sel, '$open$close', SourceRange.at(sel.start + open.length));
  }
  // Wrap each line's non-blank content separately: inline syntax can't span lines.
  final edits = <TextEdit>[];
  int? firstOpen;
  var lastCloseStart = 0, shift = 0;
  final (first, last) = src.lineSpan(sel);
  for (var l = first; l <= last; l++) {
    final lr = src.lineRange(l);
    if (src.isVerbatim(lr.start)) continue;
    final prefixEnd = lr.start + LinePrefix.parse(src.lineText(l)).length;
    var lo = [lr.start, sel.start, prefixEnd].reduce((a, b) => a > b ? a : b);
    var hi = lr.end < sel.end ? lr.end : sel.end;
    while (lo < hi && isSpaceOrTab(src.text.codeUnitAt(lo))) {
      lo++;
    }
    while (hi > lo && isSpaceOrTab(src.text.codeUnitAt(hi - 1))) {
      hi--;
    }
    if (hi <= lo) continue;
    edits
      ..add(TextEdit(SourceRange.at(lo), open))
      ..add(TextEdit(SourceRange.at(hi), close));
    firstOpen ??= lo + shift;
    shift += open.length;
    lastCloseStart = hi + shift;
    shift += close.length;
  }
  if (firstOpen == null) return null;
  if (edits.length == 2) {
    final inner = firstOpen + open.length;
    return EditResult(edits, SourceRange(inner, lastCloseStart));
  }
  return EditResult(edits, SourceRange(firstOpen, lastCloseStart + close.length));
}

/// The empty pair of [style]'s markers around a caret (`**‸**`: a toggle just typed it), or
/// null. A longer run of the marker is another style's (`**‸**` isn't italic, `***‸***` is
/// neither).
SourceRange? emptyPairAt(String text, SourceRange sel, InlineStyle style) {
  if (sel.length != 0) return null;
  final at = sel.start, open = style.open, close = style.close;
  final from = at - open.length, to = at + close.length;
  if (from < 0 || to > text.length) return null;
  if (!text.startsWith(open, from) || !text.startsWith(close, at)) return null;
  if (from > 0 && text.codeUnitAt(from - 1) == open.codeUnitAt(0)) return null;
  if (to < text.length && text.codeUnitAt(to) == close.codeUnitAt(close.length - 1)) return null;
  return SourceRange(from, to);
}

/// The smallest inline node of [kind] holding the selection. A caret must be strictly
/// inside, so a caret right after `**b**` starts new formatting instead of removing it.
InlineNode? enclosingInline(EditSource src, SourceRange sel, bool Function(InlineKind) kind) {
  final lines = {src.line(sel.start), src.line(sel.end)};
  InlineNode? best;
  for (final l in lines) {
    for (final n in src.inlinesOfLine(l)) {
      if (!kind(n.kind)) continue;
      final holds = sel.length == 0
          ? n.range.start < sel.start && sel.start < n.range.end
          : n.range.covers(sel);
      if (holds && (best == null || n.range.length < best.range.length)) best = n;
    }
  }
  return best;
}

EditResult _unwrap(InlineNode node, EditSource src, SourceRange sel) {
  final target = node.target;
  if (node.kind == InlineKind.wikiLink && target != null) {
    var shown = target.alias ?? target.target;
    final heading = target.heading;
    if (target.alias == null && heading != null) shown += '${shown.isEmpty ? '' : ' '}$heading';
    final start = node.range.start;
    return EditResult.replacing(node.range, shown, SourceRange(start, start + shown.length));
  }
  final markers = node.markers;
  int map(int o) {
    var d = 0;
    for (final r in markers) {
      if (o >= r.end) {
        d += r.length;
      } else if (o > r.start) {
        d += o - r.start;
      }
    }
    return o - d;
  }

  return EditResult([for (final m in markers) TextEdit(m, '')], SourceRange(map(sel.start), map(sel.end)));
}

/// `[selection](url)`; unwraps a link around the caret. Nothing in a code block.
EditResult? insertLink(String? url, EditSource src, SourceRange sel) {
  if (src.isVerbatim(sel.start) || src.isVerbatim(sel.end)) return null;
  final link = enclosingInline(src, sel, (k) => k == InlineKind.link);
  if (link != null) {
    final label = link.content == null ? '' : src.str(link.content!);
    return EditResult.replacing(
      link.range,
      label,
      SourceRange(link.range.start, link.range.start + label.length),
    );
  }
  final selected = src.str(sel);
  final selectionIsUrl = url == null && looksLikeUrl(selected);
  final label = selectionIsUrl ? '' : selected;
  final destination = url ?? (selectionIsUrl ? selected : '');
  final replacement = '[$label]($destination)';
  final caret = label.isEmpty
      ? sel.start +
            1 // type the label
      : destination.isEmpty
      ? sel.start +
            label.length +
            3 // type the URL
      : sel.start + replacement.length;
  return EditResult.replacing(sel, replacement, SourceRange.at(caret));
}

bool looksLikeUrl(String s) {
  final t = s.trim();
  if (t.isEmpty || t.contains(' ')) return false;
  return t.contains('://') || t.startsWith('www.') || t.startsWith('mailto:');
}
