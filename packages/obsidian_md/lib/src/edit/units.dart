import '../blocks/quote.dart';
import '../blocks/source_block.dart';
import '../chars.dart';
import '../source_range.dart';
import 'edit_source.dart';
import 'turn_into.dart' show quoteRun;

/// What block commands (move, duplicate, delete, select, drag) act on: a run of lines built
/// from the editor's line blocks — a paragraph (its consecutive lines), a list item with its
/// children, a whole list, a quote or callout, a heading, a whole block.
final class BlockUnit {
  const BlockUnit(this.first, this.last, {this.isListItem = false});

  /// First and last line (inclusive; the last one isn't blank).
  final int first, last;
  final bool isListItem;

  bool holds(int line) => first <= line && line <= last;

  /// The unit's text range, without the final line ending.
  SourceRange range(EditSource src) => src.lines(first, last);

  @override
  String toString() => 'BlockUnit($first…$last${isListItem ? ', item' : ''})';
}

bool _isItem(SourceBlock b) =>
    b.kind == BlockKind.bullet || b.kind == BlockKind.ordered || b.kind == BlockKind.task;

/// Bullet character, or the delimiter of an ordered marker: a change starts a new list.
String _markerKey(SourceBlock b) {
  final m = b.marker ?? '';
  return b.kind == BlockKind.ordered || (m.isNotEmpty && isDigit(m.codeUnitAt(0)))
      ? 'o${m[m.length - 1]}'
      : 'b$m';
}

/// Columns of whitespace at the start of line [l], after [quoteLevel] quote markers.
int _indentAfterQuote(EditSource src, int l, int quoteLevel) {
  final r = src.lineRange(l);
  final start = quoteLevel == 0 ? r.start : quotePrefixEnd(src.text, r.start, r.end, quoteLevel);
  if (start < 0) return 0;
  final end = skipSpaces(src.text, start, r.end);
  return columnsOf(src.text.substring(start, end));
}

/// Top-level units of the note; frontmatter is never one.
List<BlockUnit> topUnits(EditSource src) {
  final units = <BlockUnit>[];
  var l = 0;
  if (src.blocks.first.kind == BlockKind.frontmatter) l = src.blockLineSpan(0).$2 + 1;
  while (l < src.lineCount) {
    if (src.isBlank(l)) {
      l++;
      continue;
    }
    final bi = src.blockAtLine(l);
    final b = src.blocks[bi];
    final int last;
    if (b.quoteLevel > 0) {
      last = quoteRun(src, l)!.$2;
    } else if (_isItem(b)) {
      last = _listEnd(src, l, b);
    } else if (b.kind == BlockKind.paragraph || b.kind == BlockKind.footnote) {
      var end = l;
      while (end + 1 < src.lineCount && !src.isBlank(end + 1)) {
        final c = src.blockOfLine(end + 1);
        if (c.kind != BlockKind.paragraph || c.quoteLevel > 0) break;
        end++;
      }
      last = end;
    } else {
      last = src.blockLineSpan(bi).$2;
    }
    units.add(BlockUnit(l, last));
    l = last + 1;
  }
  return units;
}

/// Last line of the list starting with the item at line [l]. A line belongs to it when it is
/// indented to its last top item's text column ([SourceBlock.itemColumn]), an item with the
/// same marker when less (a sibling), a paragraph line without a blank line before it.
int _listEnd(EditSource src, int l, SourceBlock first) {
  final key = _markerKey(first);
  var column = first.itemColumn;
  var last = l, k = l + 1;
  var sawBlank = false;
  while (k < src.lineCount) {
    if (src.isBlank(k)) {
      sawBlank = true;
      k++;
      continue;
    }
    final bi = src.blockAtLine(k);
    final c = src.blocks[bi];
    final end = src.blockLineSpan(bi).$2;
    if (c.quoteLevel > 0 && c.outerIndent == 0) break;
    final continues = c.outerIndent > 0
        ? c.outerIndent >= column
        : _isItem(c)
        ? c.indent >= column || _markerKey(c) == key
        : _indentAfterQuote(src, k, 0) >= column || (!sawBlank && c.kind == BlockKind.paragraph);
    if (!continues) break;
    if (_isItem(c) && c.indent < column) column = c.itemColumn;
    last = end;
    k = end + 1;
    sawBlank = false;
  }
  return last;
}

/// Last line of the list item at line [l]: its children and continuation lines, the lines
/// indented to its text column ([SourceBlock.itemColumn]) and lazy paragraph lines.
int _itemEnd(EditSource src, int l, SourceBlock item, int limit) {
  var last = l, k = l + 1;
  var sawBlank = false;
  while (k <= limit) {
    if (src.isBlank(k)) {
      sawBlank = true;
      k++;
      continue;
    }
    final bi = src.blockAtLine(k);
    final c = src.blocks[bi];
    final end = src.blockLineSpan(bi).$2;
    // A quote inside the item (`- a⏎  > b`).
    final inside = item.quoteLevel == 0 && c.outerIndent >= item.itemColumn;
    if (c.quoteLevel != item.quoteLevel && !inside) break;
    final continues =
        inside ||
        (_isItem(c)
            ? c.indent >= item.itemColumn
            : _indentAfterQuote(src, k, item.quoteLevel) >= item.itemColumn ||
                  (!sawBlank && (c.kind == BlockKind.paragraph || c.kind == BlockKind.quote)));
    if (!continues) break;
    last = end;
    k = end + 1;
    sawBlank = false;
  }
  return last;
}

/// The unit at [offset] with its siblings and its index among them. List items come first
/// (with [preferListItem]), then top-level units. Null on a blank line or in frontmatter.
(BlockUnit, List<BlockUnit>, int)? unitAt(EditSource src, int offset, {bool preferListItem = true}) {
  final l = src.line(offset);
  if (src.isBlank(l)) return null;
  final top = topUnits(src);
  final ti = top.indexWhere((u) => u.holds(l));
  final block = src.blockOfLine(l);
  if (preferListItem) {
    // A quote inside a list item belongs to the item.
    final quote = block.quoteLevel > 0 && block.outerIndent == 0;
    final (int, int)? container = quote ? quoteRun(src, l) : (ti >= 0 ? (top[ti].first, top[ti].last) : null);
    if (container != null) {
      final item = _itemAt(src, l, container, quote ? block.quoteLevel : 0);
      if (item != null) return item;
    }
  }
  return ti < 0 ? null : (top[ti], top, ti);
}

(BlockUnit, List<BlockUnit>, int)? _itemAt(EditSource src, int l, (int, int) container, int q) {
  final (from, to) = container;
  final items = <(BlockUnit, int, int)>[]; // unit, text column, parent index (-1 at the top)
  final stack = <int>[];
  for (var k = from; k <= to; k++) {
    final b = src.blockOfLine(k);
    if (!_isItem(b) || b.quoteLevel != q || src.blockLines[src.blockAtLine(k)] != k) continue;
    while (stack.isNotEmpty && b.indent < items[stack.last].$2) {
      stack.removeLast();
    }
    items.add((
      BlockUnit(k, _itemEnd(src, k, b, to), isListItem: true),
      b.itemColumn,
      stack.isEmpty ? -1 : stack.last,
    ));
    stack.add(items.length - 1);
  }
  var found = -1;
  for (var i = 0; i < items.length; i++) {
    if (items[i].$1.holds(l)) found = i; // the innermost holder comes last
  }
  if (found < 0) return null;
  final parent = items[found].$3;
  final siblings = [
    for (final it in items)
      if (it.$3 == parent) it.$1,
  ];
  return (items[found].$1, siblings, siblings.indexOf(items[found].$1));
}
