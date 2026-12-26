import 'dart:math';

import '../blocks/source_block.dart';
import '../chars.dart';
import '../inline/inline_node.dart';
import '../inline/inline_parser.dart';
import '../metadata/extract.dart' show headingTextEnd;
import '../source_range.dart';
import 'edit_result.dart';
import 'edit_source.dart';
import 'units.dart';

// Move up/down, drag and drop, duplicate, delete, select, link to block.

EditResult? moveBlock(EditSource src, SourceRange sel, {required bool up}) {
  var found = unitAt(src, sel.start);
  if (found == null) return null;
  var (unit, siblings, index) = found;
  var n = up ? index - 1 : index + 1;
  if (unit.isListItem && (n < 0 || n >= siblings.length)) {
    // A list of one item moves as a block.
    if (siblings.length != 1) return null;
    found = unitAt(src, sel.start, preferListItem: false);
    if (found == null) return null;
    (unit, siblings, index) = found;
    n = up ? index - 1 : index + 1;
  }
  if (n < 0 || n >= siblings.length) return null;
  final other = siblings[n].range(src), mine = unit.range(src);
  final (a, b) = up ? (other, mine) : (mine, other);
  final sep = src.text.substring(a.end, b.start);
  // Where the moved unit lands; the selection moves with it and stays inside it.
  final landed = up ? a.start : a.start + b.length + sep.length;
  final landedEnd = landed + mine.length;
  // (A caret between the `\r` and `\n` of a CRLF line is past the unit's end.)
  final caret = (landed + sel.start - mine.start).clamp(landed, landedEnd);
  final end = caret + sel.length;
  return EditResult.replacing(
    SourceRange(a.start, b.end),
    '${src.str(b)}$sep${src.str(a)}',
    SourceRange(caret, end > landedEnd ? landedEnd : end),
  );
}

/// Drag and drop of top-level block [from] to before block [to] (or the end).
EditResult? dragBlock(int from, int to, EditSource src) {
  final blocks = topUnits(src);
  if (from < 0 || from >= blocks.length || to < 0 || to > blocks.length) return null;
  if (to == from || to == from + 1) return null;
  final moving = blocks[from].range(src);
  final text = src.str(moving);
  // Remove the block with the blank lines after it (or before it, when it's the last).
  final SourceRange removal;
  if (from + 1 < blocks.length) {
    removal = SourceRange(moving.start, blocks[from + 1].range(src).start);
  } else if (from > 0) {
    removal = SourceRange(blocks[from - 1].range(src).end, moving.end);
  } else {
    removal = moving;
  }
  final atEnd = to == blocks.length;
  final insertAt = atEnd ? blocks.last.range(src).end : blocks[to].range(src).start;
  final insertion = atEnd ? '\n\n$text' : '$text\n\n';
  final shift = removal.end <= insertAt ? removal.length : 0;
  final newStart = insertAt - shift + (atEnd ? 2 : 0);
  return EditResult([
    TextEdit(removal, ''),
    TextEdit(SourceRange.at(insertAt), insertion),
  ], SourceRange.at(newStart));
}

EditResult? duplicateBlock(EditSource src, SourceRange sel) {
  final found = unitAt(src, sel.start);
  if (found == null) return null;
  final r = found.$1.range(src);
  final sep = found.$1.isListItem ? '\n' : '\n\n';
  final copy = r.end + sep.length;
  final caret = (copy + sel.start - r.start).clamp(copy, copy + r.length);
  final end = caret + sel.length;
  return EditResult.replacing(
    SourceRange.at(r.end),
    '$sep${src.str(r)}',
    SourceRange(caret, end > copy + r.length ? copy + r.length : end),
  );
}

EditResult? deleteBlock(EditSource src, SourceRange sel) {
  final found = unitAt(src, sel.start);
  if (found == null) return null;
  final (unit, siblings, index) = found;
  final r = unit.range(src);
  final SourceRange removal;
  if (unit.isListItem) {
    final nl = src.newlineAfter(unit.last).length;
    if (nl > 0) {
      removal = SourceRange(r.start, r.end + nl);
    } else if (unit.first > 0) {
      removal = SourceRange(src.lineRange(unit.first - 1).end, r.end);
    } else {
      removal = r;
    }
  } else if (index + 1 < siblings.length) {
    removal = SourceRange(r.start, siblings[index + 1].range(src).start);
  } else if (index > 0) {
    removal = SourceRange(siblings[index - 1].range(src).end, r.end);
  } else {
    removal = r;
  }
  return EditResult.replacing(removal, '', SourceRange.at(removal.start));
}

EditResult? selectBlock(EditSource src, SourceRange sel) {
  final found = unitAt(src, sel.start);
  return found == null ? null : EditResult(const [], found.$1.range(src));
}

/// Result of "Copy link to block".
final class BlockLink {
  const BlockLink(this.link, {this.edit, this.blockId});

  /// `[[Note#^id]]` or `[[Note#Heading]]`.
  final String link;

  /// Adds the `^id` (null when the block has one already, or for a heading).
  final EditResult? edit;

  /// Null for heading links.
  final String? blockId;
}

String randomBlockId([Random? random]) {
  const alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final r = random ?? Random();
  return String.fromCharCodes([for (var i = 0; i < 6; i++) alphabet.codeUnitAt(r.nextInt(alphabet.length))]);
}

final _soleBlockId = RegExp(r'^\s*\^([A-Za-z0-9-]+)\s*$');

/// A link to the block at the caret, adding a `^id` when it has none. Headings link by text.
BlockLink? blockLink(String noteName, EditSource src, SourceRange sel, String Function() makeId) {
  final found = unitAt(src, sel.start);
  if (found == null) return null;
  final (unit, siblings, index) = found;
  final first = src.blockOfLine(unit.first);
  String link(String id) => '[[$noteName#^$id]]';

  if (first.kind == BlockKind.heading && !unit.isListItem) {
    final start = src.lineRange(unit.first).start;
    final cs = start + first.prefixLength;
    final title = src.text.substring(cs, headingTextEnd(src.text, cs, start + first.contentEnd));
    return BlockLink('[[$noteName#${title.trim()}]]');
  }

  // Paragraphs and list items carry the id at the end of their text.
  final textLine = unit.isListItem
      ? unit.first
      : (first.kind == BlockKind.paragraph || first.kind == BlockKind.footnote ? unit.last : null);
  if (textLine != null) {
    final block = src.blockOfLine(textLine);
    final start = src.lineRange(textLine).start;
    final cs = start + block.prefixLength, ce = start + block.contentEnd;
    final nodes = parseInline(src.text, cs, ce, true);
    if (nodes.isNotEmpty && nodes.last.kind == InlineKind.blockId) {
      final existing = nodes.last.name!;
      return BlockLink(link(existing), blockId: existing);
    }
    final id = makeId();
    final at = trimEnd(src.text, cs, ce);
    return BlockLink(link(id), blockId: id, edit: EditResult.replacing(SourceRange.at(at), ' ^$id', sel));
  }
  // Tables, code, quotes, callouts: the id goes on its own line after the block.
  if (index + 1 < siblings.length) {
    final next = siblings[index + 1];
    final m = next.first == next.last ? _soleBlockId.firstMatch(src.lineText(next.first)) : null;
    if (m != null) return BlockLink(link(m[1]!), blockId: m[1]);
  }
  final id = makeId();
  return BlockLink(
    link(id),
    blockId: id,
    edit: EditResult.replacing(SourceRange.at(unit.range(src).end), '\n\n^$id', sel),
  );
}
