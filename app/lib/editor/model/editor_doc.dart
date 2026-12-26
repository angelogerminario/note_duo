import 'package:obsidian_md/obsidian_md.dart';

import 'text_sel.dart';

/// A block of the note: a slice of [EditorDoc.text] with an id that survives edits elsewhere.
final class EditorBlock {
  const EditorBlock(this.id, this.block, this.start);

  final int id;
  final SourceBlock block;

  /// Offset of the block in the note.
  final int start;

  int get end => start + block.source.length;
  BlockKind get kind => block.kind;

  /// Where the caret may start in [SourceBlock.source]: after the prefix (drawn as gutter
  /// widgets, atomic) for list items, tasks and quotes; 0 for headings (their `#`s are text,
  /// shown on the caret's line as in Obsidian), whole blocks and rules.
  int get fieldStart => switch (block.kind) {
    BlockKind.rule || BlockKind.heading => 0,
    _ => block.prefixLength,
  };

  /// Note offsets of the caret-able range: `[contentStart, contentEnd]`.
  int get contentStart => start + fieldStart;
  int get contentEnd => start + block.contentEnd;

  /// The text the block shows and the caret moves in (no prefix, no line ending).
  String get fieldText => block.source.substring(fieldStart, block.contentEnd);

  @override
  String toString() => 'EditorBlock($id, ${block.kind.name} at $start)';
}

/// One replacement made in the text: at [from], [removed] became [inserted]; the selection
/// went from [before] to [after]. Undo replays it backwards.
final class DocChange {
  const DocChange(this.from, this.removed, this.inserted, this.before, this.after);

  final int from;
  final String removed, inserted;
  final TextSel before, after;

  /// Where the inserted text ends.
  int get insertedEnd => from + inserted.length;

  @override
  String toString() => 'DocChange($from, "$removed" → "$inserted")';
}

/// The open note: one text (the truth, the file exactly), its blocks (a view of it, with ids
/// stable across edits elsewhere) and the selection (internal EDITOR §1). Every edit is one
/// replacement in [text]; nothing is regenerated from the blocks.
final class EditorDoc {
  /// [blocks]: `splitBlocks(text)` when already made (a big note is split in a worker).
  EditorDoc(String text, {List<SourceBlock>? blocks}) : _text = text {
    _blocks = _derive(blocks ?? splitBlocks(text), const []);
  }

  String _text;
  late List<EditorBlock> _blocks;
  TextSel _selection = const TextSel.collapsed(0);
  int _nextId = 1;

  /// Counts the changes to [text] (not to the selection).
  int revision = 0;

  String get text => _text;
  List<EditorBlock> get blocks => _blocks;
  TextSel get selection => _selection;

  /// The note's line ending, for new lines: CRLF when its first line ends so.
  String get lineEnding {
    final nl = _text.indexOf('\n');
    return nl > 0 && _text.codeUnitAt(nl - 1) == 0x0D ? '\r\n' : '\n';
  }

  /// [text] from elsewhere (pasted, dropped) with this note's line endings: Windows' apps copy
  /// theirs with CRLF, and a note never mixes the two.
  String withLineEndings(String text) => text.replaceAll(RegExp(r'\r\n?|\n'), lineEnding);

  Map<int, int>? _indexById;

  /// Each block's index by its id.
  Map<int, int> get indexById => _indexById ??= {for (final (i, b) in _blocks.indexed) b.id: i};

  int indexOf(int id) => indexById[id] ?? -1;

  /// Index of the block holding [offset]. An offset right after a line ending belongs to the
  /// next line; the end of the note to the last block.
  int blockIndexAt(int offset) {
    var lo = 0, hi = _blocks.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_blocks[mid].start <= offset) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  EditorBlock blockAt(int offset) => _blocks[blockIndexAt(offset)];

  // MARK: Tables as text

  /// Whether tables are drawn as grids, the caret going through their cells' text only
  /// (internal EDITOR §6): in live preview, not in source mode. The editor with the focus sets it.
  bool gridTables = true;

  /// The table showing its Markdown (Edit as Markdown) until the caret leaves it.
  int? rawTable;

  final _tables = Expando<_Parsed>('tables');

  /// [b]'s cells when it is a table drawn as a grid in live preview (not one shown as
  /// Markdown); null otherwise. An editor in source mode draws none.
  TableText? tableOf(EditorBlock b) {
    if (b.kind != BlockKind.table || b.id == rawTable) return null;
    final t = (_tables[b.block] ??= _Parsed(TableText.of(b.block))).text;
    return t == null || t.cells.isEmpty ? null : t;
  }

  /// [b]'s cells when the caret goes through them as a grid's ([gridTables]); null otherwise.
  TableText? gridOf(EditorBlock b) => gridTables ? tableOf(b) : null;

  /// Where the caret first stands in [b]: a grid table's first cell.
  int caretStart(EditorBlock b) => switch (gridOf(b)) {
    final t? => b.start + t.cells.first.text.start,
    null => b.contentStart,
  };

  /// Where the caret last stands in [b]: a grid table's last cell's end.
  int caretEnd(EditorBlock b) => switch (gridOf(b)) {
    final t? => b.start + t.cells.last.text.end,
    null => b.contentEnd,
  };

  /// The line the caret at [offset] is on, for Home, End and words: its block's content, a
  /// grid table's cell.
  (int, int) lineAround(int offset) {
    final b = blockAt(offset);
    return switch (gridOf(b)?.cellAt(offset - b.start)) {
      final c? => (b.start + c.text.start, b.start + c.text.end),
      null => (b.contentStart, b.contentEnd),
    };
  }

  /// Where the caret goes from the line at [offset] to the next one ([forward]) or the one
  /// before: the next cell's start or the previous cell's end in a grid table, else the next
  /// block's first place or the previous block's last; null at the note's edge.
  int? besideLine(int offset, bool forward) {
    final i = blockIndexAt(offset), b = _blocks[i];
    if (gridOf(b) case final t?) {
      final k = t.indexAt(offset - b.start) + (forward ? 1 : -1);
      if (k >= 0 && k < t.cells.length) {
        final c = t.cells[k].text;
        return b.start + (forward ? c.start : c.end);
      }
    }
    final j = forward ? i + 1 : i - 1;
    if (j < 0 || j >= _blocks.length) return null;
    return forward ? caretStart(_blocks[j]) : caretEnd(_blocks[j]);
  }

  /// Moves [offset] out of atomic ranges: a line's prefix, the inside of a line ending, a
  /// grid table's pipes and padding.
  int clamp(int offset) {
    final o = offset.clamp(0, _text.length);
    final b = blockAt(o);
    if (gridOf(b) case final t?) return b.start + t.snap(o - b.start);
    return o.clamp(b.contentStart, b.contentEnd);
  }

  /// [s] out of atomic ranges. A range may end at a line's very start (before its prefix):
  /// a selected block takes its marker along (Copy gives it, a delete removes it); and at the
  /// note's end.
  TextSel normalize(TextSel s) {
    if (s.isCollapsed) return TextSel.collapsed(clamp(s.head));
    int end(int o) =>
        o == _text.length || (o >= 0 && o < _text.length && blockAt(o).start == o) ? o : clamp(o);
    return TextSel(end(s.anchor), end(s.head));
  }

  void select(TextSel s) => _selection = normalize(s);

  /// Replaces `[from, to)` with [insert]; the selection becomes [selection] (default: a caret
  /// after the insert), moved out of atomic ranges.
  DocChange replace(int from, int to, String insert, {TextSel? selection}) {
    final before = _selection;
    final removed = _text.substring(from, to);
    _text = _text.replaceRange(from, to, insert);
    final next = resplitBlocks(
      _text,
      [for (final b in _blocks) b.block],
      from: from,
      removed: removed.length,
      inserted: insert.length,
    );
    _blocks = _derive(next, _blocks);
    _indexById = null;
    revision++;
    _selection = normalize(selection ?? TextSel.collapsed(from + insert.length));
    return DocChange(from, removed, insert, before, _selection);
  }

  /// Takes [next] (the file changed elsewhere) as one replacement of what differs, so the
  /// blocks around it keep their ids and the selection maps through it (internal EDITOR §7). Null
  /// when nothing differs.
  DocChange? adopt(String next) {
    final old = _text;
    if (old == next) return null;
    var start = 0;
    final shortest = old.length < next.length ? old.length : next.length;
    while (start < shortest && old.codeUnitAt(start) == next.codeUnitAt(start)) {
      start++;
    }
    var endOld = old.length, endNew = next.length;
    while (endOld > start && endNew > start && old.codeUnitAt(endOld - 1) == next.codeUnitAt(endNew - 1)) {
      endOld--;
      endNew--;
    }
    // Never split a surrogate pair or a CRLF between the change and what stays.
    while (start > 0 && _joined(old, start)) {
      start--;
    }
    while (endOld < old.length && _joined(old, endOld)) {
      endOld++;
      endNew++;
    }
    final inserted = next.substring(start, endNew);
    int map(int o) => o <= start
        ? o
        : o >= endOld
        ? o + endNew - endOld
        : start + inserted.length;
    return replace(start, endOld, inserted, selection: _selection.map(map));
  }

  /// Whether [at] is inside a surrogate pair or a CRLF of [text].
  static bool _joined(String text, int at) {
    if (at <= 0 || at >= text.length) return false;
    final a = text.codeUnitAt(at - 1), b = text.codeUnitAt(at);
    return (a == 0x0D && b == 0x0A) || (a >= 0xD800 && a <= 0xDBFF && b >= 0xDC00 && b <= 0xDFFF);
  }

  /// Gives blocks offsets, and old ids to blocks whose source didn't change (common prefix
  /// and suffix; the changed middle reuses ids from the front). Those that are the same are the old
  /// objects: what is known of one (a table's cells, its footnote marks) stays with it.
  List<EditorBlock> _derive(List<SourceBlock> next, List<EditorBlock> old) {
    var p = 0;
    while (p < old.length && p < next.length && old[p].block.source == next[p].source) {
      p++;
    }
    var s = 0;
    while (s < old.length - p &&
        s < next.length - p &&
        old[old.length - 1 - s].block.source == next[next.length - 1 - s].source) {
      s++;
    }
    final oldMiddle = old.length - p - s;
    final result = <EditorBlock>[];
    var start = 0;
    for (var i = 0; i < next.length; i++) {
      final was = i < p
          ? old[i]
          : i >= next.length - s
          ? old[old.length - (next.length - i)]
          : i - p < oldMiddle
          ? old[i]
          : null;
      final block = was != null && was.block == next[i] ? was.block : next[i];
      result.add(EditorBlock(was?.id ?? _nextId++, block, start));
      start += block.source.length;
    }
    return result;
  }
}

/// A table block parsed once (an [Expando] can't hold null).
final class _Parsed {
  const _Parsed(this.text);
  final TableText? text;
}
