import '../blocks/source_block.dart';
import '../blocks/table.dart';
import '../chars.dart';
import '../source_range.dart';
import 'edit_result.dart';
import 'table_edits.dart';

/// A cell of a pipe table as the caret sees it (internal EDITOR §6). Ranges are in the table
/// block's source.
final class PipeTableCell {
  const PipeTableCell(this.row, this.column, this.text, this.content, this.slice);

  /// Row 0 is the header.
  final int row, column;

  /// Where the caret goes: from the text's first character to its end, with the spaces typed
  /// after it, but not the one padding the closing pipe. An empty cell's is one place, by its
  /// closing pipe.
  final SourceRange text;

  /// The text without the spaces around it: what the cell shows.
  final SourceRange content;

  /// Between the cell's pipes (a row's edge without one).
  final SourceRange slice;

  /// Whether a space sits between the text and the closing pipe.
  bool get padded => text.end < slice.end;

  @override
  String toString() => 'PipeTableCell($row, $column, $text)';
}

/// A table's text as the caret goes through it, like any text:
/// the cells in reading order, the pipes, padding and delimiter row between them atomic.
/// Typing in a cell is a slice of the source ([input]): a `|` typed is escaped, a line break
/// becomes `<br>`, an empty cell gets a space each side, and a key that would reach out of a
/// cell (Backspace at its start) changes nothing.
final class TableText {
  TableText._(this.edits, this._rows, this.cells);

  /// Null when [block] isn't a table.
  static TableText? of(SourceBlock block) {
    final edits = TableEdits.of(block);
    if (edits == null) return null;
    final s = block.source;
    final t = edits.table;
    final rows = [
      for (final (i, r) in [t.header, ...t.rows].indexed) _cellsOf(s, r, i, t.columns),
    ];
    return TableText._(edits, rows, [for (final r in rows) ...r]);
  }

  final TableEdits edits;
  final List<List<PipeTableCell>> _rows;

  /// Every cell in reading order (a short row's missing cells aren't there).
  final List<PipeTableCell> cells;

  PipeTable get table => edits.table;
  String get _s => edits.block.source;

  /// The header and the data rows.
  int get rowCount => _rows.length;

  /// Row [row]'s cells (0 is the header).
  List<PipeTableCell> row(int row) => _rows[row];

  /// Cell ([row], [column]); null past a short row's end.
  PipeTableCell? cell(int row, int column) {
    if (row < 0 || row >= _rows.length) return null;
    final r = _rows[row];
    return column >= 0 && column < r.length ? r[column] : null;
  }

  /// The index in [cells] of the cell whose text holds [offset] (its ends too), else -1.
  int indexAt(int offset) {
    var lo = 0, hi = cells.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final t = cells[mid].text;
      if (offset < t.start) {
        hi = mid - 1;
      } else if (offset > t.end) {
        lo = mid + 1;
      } else {
        return mid;
      }
    }
    return -1;
  }

  /// The cell holding [offset], or null.
  PipeTableCell? cellAt(int offset) {
    final i = indexAt(offset);
    return i < 0 ? null : cells[i];
  }

  /// [offset] moved into a cell's text, on its own line: a line's prefix and its first pipe
  /// go to its first cell, a pipe to the end of the cell before it, the space after a pipe to
  /// the start of the cell after it, the line's end to its last cell; the delimiter row to the
  /// header's cell above.
  int snap(int offset) {
    if (cells.isEmpty || indexAt(offset) >= 0) return offset;
    final t = table;
    final lines = [
      (_rows[0], t.header.range),
      (_rows[0], t.delimiter),
      for (var i = 0; i < t.rows.length; i++) (_rows[i + 1], t.rows[i].range),
    ];
    for (final (k, (row, range)) in lines.indexed) {
      if (offset < _lineStart(range.start) || offset >= _nextLineStart(range.end)) continue;
      if (row.isEmpty) break;
      if (k == 1) return _underHeader(offset, row);
      for (final c in row) {
        if (offset < c.text.start) return c.text.start;
        if (offset <= c.slice.end) return c.text.end;
      }
      return row.last.text.end;
    }
    return offset < cells.first.text.start ? cells.first.text.start : cells.last.text.end;
  }

  /// The header cell over [offset] in the delimiter row: its end.
  int _underHeader(int offset, List<PipeTableCell> header) {
    final d = splitTableRow(_s, table.delimiter.start, table.delimiter.end);
    var column = 0;
    if (d != null) {
      final lead = d.pipes.isNotEmpty && d.pipes.first.start == d.range.start;
      for (final p in lead ? d.pipes.skip(1) : d.pipes) {
        if (p.start < offset) column++;
      }
    }
    return header[column.clamp(0, header.length - 1)].text.end;
  }

  /// What typing [insert] over `[from, to)` does in the table; null when the range isn't all
  /// in cells' text (it reaches a pipe, a line's edge: nothing for the cells to take). In one
  /// cell it is that cell's slice; across cells, the first takes the text and the others are
  /// emptied. While the IME is [composing] the text goes in as typed.
  EditResult? input(int from, int to, String insert, {bool composing = false}) {
    final i = indexAt(from);
    final j = from == to ? i : indexAt(to);
    if (i < 0 || j < 0 || j < i) return null;
    final first = cells[i];
    final text = composing ? insert : cellText(insert, afterBackslash: _escaping(from));
    if (i == j) {
      if (!composing && first.text.isEmpty && text.isNotEmpty) {
        // An empty cell: one space each side of the text (none at a row's edge without a pipe).
        final lead = _afterPipe(first.slice.start) ? ' ' : '';
        return EditResult([
          TextEdit(first.slice, '$lead$text '),
        ], SourceRange.at(first.slice.start + lead.length + text.length));
      }
      // At the end with no space before the closing pipe: one goes in after the text, so a
      // space typed at the end stays the cell's.
      final pad = !composing && to == first.text.end && !first.padded && _closed(first) && text.isNotEmpty;
      return EditResult([
        TextEdit(SourceRange(from, to), pad ? '$text ' : text),
      ], SourceRange.at(from + text.length));
    }
    final edits = <TextEdit>[
      if (from < first.text.end || text.isNotEmpty) TextEdit(SourceRange(from, first.text.end), text),
      for (var k = i + 1; k < j; k++)
        if (!cells[k].content.isEmpty) TextEdit(cells[k].content, ''),
      if (cells[j].text.start < to) TextEdit(SourceRange(cells[j].text.start, to), ''),
    ];
    // Nothing in the cells (Delete at a cell's end, the next one's start right after a pipe).
    if (edits.isEmpty) return null;
    return EditResult(edits, SourceRange.at(from + text.length));
  }

  bool _closed(PipeTableCell c) => c.slice.end < _s.length && _s.codeUnitAt(c.slice.end) == pipe;

  bool _afterPipe(int at) => at > 0 && _s.codeUnitAt(at - 1) == pipe;

  /// Whether the character before [at] escapes the next one (an unescaped `\`).
  bool _escaping(int at) {
    var n = 0;
    while (at - n - 1 >= 0 && _s.codeUnitAt(at - n - 1) == backslash) {
      n++;
    }
    return n.isOdd;
  }

  int _lineStart(int offset) => offset == 0 ? 0 : _s.lastIndexOf('\n', offset - 1) + 1;

  int _nextLineStart(int offset) {
    final nl = _s.indexOf('\n', offset);
    return nl < 0 ? _s.length + 1 : nl + 1;
  }
}

/// [text] as a cell's: its unescaped `|` escaped (not one right after a `\` before it:
/// [afterBackslash]), its line breaks `<br>`.
String cellText(String text, {bool afterBackslash = false}) {
  final out = StringBuffer();
  var escaped = afterBackslash;
  for (var i = 0; i < text.length; i++) {
    final c = text.codeUnitAt(i);
    if (escaped) {
      escaped = false;
      if (c != 0x0A && c != 0x0D) {
        out.writeCharCode(c);
        continue;
      }
    }
    if (c == 0x0D || c == 0x0A) {
      if (c == 0x0D && i + 1 < text.length && text.codeUnitAt(i + 1) == 0x0A) i++;
      out.write('<br>');
    } else if (c == pipe) {
      out.write(r'\|');
    } else {
      if (c == backslash) escaped = true;
      out.writeCharCode(c);
    }
  }
  return out.toString();
}

/// Row [index]'s cells as the caret sees them.
List<PipeTableCell> _cellsOf(String s, PipeTableRow r, int index, int columns) {
  final lead = r.pipes.isNotEmpty && r.pipes.first.start == r.range.start;
  final closing = lead ? r.pipes.skip(1).toList() : r.pipes;
  var start = lead ? r.pipes.first.end : r.range.start;
  final out = <PipeTableCell>[];
  for (var k = 0; k < r.cells.length && k < columns; k++) {
    final content = r.cells[k];
    final pipeAt = k < closing.length ? closing[k].start : null;
    final end = pipeAt ?? _lineEndOf(s, r.range.end);
    final slice = SourceRange(start, end);
    final int textEnd;
    if (pipeAt == null) {
      textEnd = end; // a row's last cell without a pipe: up to the line's end
    } else {
      final after = content.isEmpty ? start : content.end;
      textEnd = end - 1 >= after && isSpaceOrTab(s.codeUnitAt(end - 1)) ? end - 1 : end;
    }
    final textStart = content.isEmpty ? textEnd : content.start;
    out.add(PipeTableCell(index, k, SourceRange(textStart, textEnd), content, slice));
    if (pipeAt != null) start = closing[k].end;
  }
  return out;
}

int _lineEndOf(String s, int offset) {
  final nl = s.indexOf('\n', offset);
  if (nl < 0) return s.length;
  return nl > 0 && s.codeUnitAt(nl - 1) == 0x0D ? nl - 1 : nl;
}
