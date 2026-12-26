part of 'split.dart';

/// [splitBlocks] of [text], which was [old]'s text until the [removed] characters at [from] became
/// [inserted] others: only the lines around the edit are split, the rest are [old]'s own blocks
/// (the same objects). Always equal to a full split.
///
/// It starts at the last block before the edit that starts afresh and that nothing in the edit can
/// reach, and ends where a block that starts afresh is again as it was.
List<SourceBlock> resplitBlocks(
  String text,
  List<SourceBlock> old, {
  required int from,
  required int removed,
  required int inserted,
}) {
  final keep = _untouched(old, from);
  if (keep == 0) return _until(_Splitter(text), 0, 0, old, from, removed, inserted);
  final before = old.sublist(0, keep);
  final start = before.fold(0, (at, b) => at + b.source.length);
  return _until(_Splitter.after(text, before, start), start, keep, old, from, removed, inserted);
}

/// Whether the split of what follows `blocks[i]` depends on nothing before it: at the margin, outside
/// quotes and lists, no callout and no list item is open after it. The same holds for a block's place
/// in lists.
bool startsAfresh(List<SourceBlock> blocks, int i) {
  final b = blocks[i];
  if (b.quoteLevel > 0 || b.indent > 0 || b.outerIndent > 0 || b.source.isEmpty) return false;
  return switch (b.kind) {
    BlockKind.heading || BlockKind.rule || BlockKind.footnote => true,
    BlockKind.paragraph => i == 0 || blocks[i - 1].kind == BlockKind.blank,
    BlockKind.blank ||
    BlockKind.bullet ||
    BlockKind.ordered ||
    BlockKind.task ||
    BlockKind.quote ||
    BlockKind.calloutHeader => false,
    _ => !isSpaceOrTab(b.source.codeUnitAt(0)),
  };
}

/// How many of [old]'s blocks an edit at [from] can't change, the last of them one that
/// [startsAfresh]; 0 when there is none.
int _untouched(List<SourceBlock> old, int from) {
  // The blocks ending before the edit's line. One that looked for its end down to the end of the note
  // and found none may find it now: nothing from it on is sure.
  var count = 0, end = 0;
  for (final b in old) {
    end += b.source.length;
    if (end > from || !b.source.endsWith('\n') || _looksFarther(b, first: count == 0)) break;
    count++;
  }
  // A line may be a table's header for the line under it; a table, an HTML block and indented code go
  // on as far as the lines after them say, the code over blank lines.
  while (count > 0 && old[count - 1].kind == BlockKind.blank) {
    count--;
  }
  count--;
  while (count > 0 && !startsAfresh(old, count - 1)) {
    count--;
  }
  return count < 0 ? 0 : count;
}

/// Whether [b] is a line that would open something (a fence, a formula, a comment, the frontmatter)
/// if the end of it came later.
bool _looksFarther(SourceBlock b, {required bool first}) {
  if (first && b.kind != BlockKind.frontmatter && b.source.trimLeft().startsWith('---')) return true;
  switch (b.kind) {
    case BlockKind.code:
      return !b.closed;
    case BlockKind.math || BlockKind.comment || BlockKind.frontmatter || BlockKind.html || BlockKind.blank:
      return false;
    default:
      if (!b.source.contains(r'$$') && !b.source.contains('%%')) return false;
      var s = b.source.trimLeft();
      while (s.startsWith('>')) {
        s = s.substring(1).trimLeft();
      }
      return s.startsWith(r'$$') || s.startsWith('%%');
  }
}

/// Splits on with [splitter], whose blocks are the first [kept] of [old] up to [start], until a block
/// after the edit is as it was and [startsAfresh]: from there on the old ones stand.
List<SourceBlock> _until(
  _Splitter splitter,
  int start,
  int kept,
  List<SourceBlock> old,
  int from,
  int removed,
  int inserted,
) {
  final blocks = splitter.blocks;
  // `old[o]` starts at `oldAt`, the block just split at `at`.
  var o = kept, oldAt = start, at = start;
  var i = kept == 0 ? splitter._frontmatter() : 0, seen = kept;
  while (true) {
    for (; seen < blocks.length; seen++) {
      final b = blocks[seen];
      if (at >= from + inserted) {
        final was = at - inserted + removed;
        while (o < old.length && oldAt < was) {
          oldAt += old[o++].source.length;
        }
        if (o < old.length &&
            oldAt == was &&
            old[o] == b &&
            startsAfresh(blocks, seen) &&
            startsAfresh(old, o)) {
          return blocks
            ..removeLast()
            ..addAll(old.getRange(o, old.length));
        }
      }
      at += b.source.length;
    }
    if (!splitter._has(i)) return splitter._ended();
    i = splitter._wholeAt(i) ?? splitter._line(i);
  }
}
