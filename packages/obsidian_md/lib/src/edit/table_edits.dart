import '../blocks/source_block.dart';
import '../blocks/table.dart';
import '../chars.dart';
import '../source_range.dart';
import 'edit_result.dart';

/// The visual table editor's changes (internal PARITY M7), as slices of the table block's source: a cell
/// edit replaces that cell's text, a row is one line in or out, a column a slice of each line. The
/// rest of the table keeps its bytes (no re-padding). Ranges are in the
/// block's source; rows count from 0 at the header, so data row `i` is row `i + 1`.
final class TableEdits {
  TableEdits._(this.block, this.table);

  final SourceBlock block;
  final PipeTable table;

  /// Null when [block] isn't a table.
  static TableEdits? of(SourceBlock block) {
    final table = parseTable(block);
    return table == null ? null : TableEdits._(block, table);
  }

  String get _s => block.source;

  /// Row [row] (0 = the header).
  PipeTableRow rowAt(int row) => row == 0 ? table.header : table.rows[row - 1];

  /// The text of cell ([row], [column]); empty past a short row's end.
  String cellText(int row, int column) {
    final r = rowAt(row);
    return column < r.cells.length ? r.cells[column].of(_s) : '';
  }

  /// Cell ([row], [column]) set to [text]: one line, its pipes escaped.
  List<TextEdit> setCell(int row, int column, String text) {
    final clean = escapeTablePipes(text.replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ').trim());
    final r = rowAt(row);
    if (column < r.cells.length) {
      final cell = r.cells[column];
      if (cell.of(_s) == clean) return const [];
      if (!cell.isEmpty) return [TextEdit(cell, clean)];
      // An empty cell's range sits on its closing pipe: the spaces between its pipes become
      // one on each side of the text (none at a row's edge without a pipe).
      final slice = _slices(r).where((s) => s.start <= cell.start && cell.start <= s.end).firstOrNull ?? cell;
      final before = slice.start > r.range.start || _leadingPipe(r) ? ' ' : '';
      final after = slice.end < r.range.end || _trailingPipe(r) ? ' ' : '';
      return [TextEdit(slice, '$before$clean$after')];
    }
    // A short row: the missing cells first.
    final missing = '   |' * (column - r.cells.length);
    final open = _trailingPipe(r) ? '' : ' |';
    return [TextEdit(SourceRange.at(r.range.end), '$open$missing $clean |')];
  }

  /// An empty row before data row [index] (after the last one when it's the row count).
  List<TextEdit> insertRow(int index) {
    final reference = table.rows.isEmpty ? table.header : table.rows[index.clamp(0, table.rows.length - 1)];
    final prefix = _s.substring(_lineStart(reference.range.start), reference.range.start);
    final line = '$prefix|${'   |' * table.columns}';
    if (index < table.rows.length) {
      return [TextEdit(SourceRange.at(_lineStart(table.rows[index].range.start)), '$line\n')];
    }
    final last = table.rows.isEmpty ? table.delimiter : table.rows.last.range;
    return [TextEdit(SourceRange.at(_lineEnd(last.end)), '\n$line')];
  }

  /// Data row [index]'s line taken out.
  List<TextEdit> deleteRow(int index) {
    final range = table.rows[index].range;
    final start = _lineStart(range.start), nl = _s.indexOf('\n', range.end);
    if (nl >= 0) return [TextEdit(SourceRange(start, nl + 1), '')];
    // The block's last line: the line break before it goes too.
    var from = start;
    if (from > 0) from--;
    if (from > 0 && _s.codeUnitAt(from - 1) == 0x0D) from--;
    return [TextEdit(SourceRange(from, _s.length), '')];
  }

  /// An empty column before [column] (at the right end when it's the column count).
  List<TextEdit> insertColumn(int column) => [
    for (final (r, content) in _lines(header: '   ', delimiter: '---', cell: '   '))
      ?_insertCell(r, column, content),
  ];

  /// Column [column] taken out of every row; nothing when it's the only one.
  List<TextEdit> deleteColumn(int column) {
    if (table.columns < 2) return const [];
    return [for (final (r, _) in _lines()) ?_deleteCell(r, column)];
  }

  /// Column [column]'s alignment, written in the delimiter row (its dashes kept).
  List<TextEdit> setAlignment(int column, TableAlignment alignment) {
    final cells = _delimiterRow().cells;
    if (column >= cells.length) return const [];
    final cell = cells[column];
    final dashes = '-' * cell.of(_s).replaceAll(':', '').length.clamp(3, 1000);
    final text = switch (alignment) {
      TableAlignment.none => dashes,
      TableAlignment.left => ':$dashes',
      TableAlignment.center => ':$dashes:',
      TableAlignment.right => '$dashes:',
    };
    return cell.of(_s) == text ? const [] : [TextEdit(cell, text)];
  }

  // MARK: Moves

  /// Data row [from] moved to [to] (indexes among the data rows; the header stays): the rows
  /// between shift by one. Each row's text moves, every line keeps its own prefix (a quote's
  /// `> `), and only the rows from [from] to [to] change.
  List<TextEdit> moveRow(int from, int to) {
    final rows = table.rows;
    if (from == to || from < 0 || to < 0 || from >= rows.length || to >= rows.length) return const [];
    final texts = [for (final r in rows) r.range.of(_s)];
    texts.insert(to, texts.removeAt(from));
    final (lo, hi) = from < to ? (from, to) : (to, from);
    return [for (var i = lo; i <= hi; i++) TextEdit(rows[i].range, texts[i])];
  }

  /// Column [from] moved to [to], in every line (the delimiter's alignment with it): each
  /// cell's slice between its pipes moves with its spaces (a row without outer pipes is written
  /// `a | b`). A short row gets the empty cells it needs first.
  List<TextEdit> moveColumn(int from, int to) {
    final n = table.columns;
    if (from == to || from < 0 || to < 0 || from >= n || to >= n) return const [];
    return [for (final (r, _) in _lines()) ?_moveCell(r, from, to)];
  }

  TextEdit? _moveCell(PipeTableRow r, int from, int to) {
    final slices = _slices(r);
    if (slices.isEmpty) return null;
    final n = table.columns;
    final kept = slices.length < n ? slices : slices.sublist(0, n);
    final texts = [for (final c in kept) c.of(_s), for (var k = kept.length; k < n; k++) '   '];
    texts.insert(to, texts.removeAt(from));
    final span = SourceRange(kept.first.start, kept.last.end);
    // Without outer pipes the edge cells have no outer space: written `a | b` again.
    final text = _leadingPipe(r) ? texts.join('|') : [for (final t in texts) t.trim()].join(' | ');
    return span.of(_s) == text ? null : TextEdit(span, text);
  }

  /// [r]'s cells as the slices between its pipes, spaces kept.
  List<SourceRange> _slices(PipeTableRow r) {
    final lead = _leadingPipe(r);
    var start = lead ? r.pipes.first.end : r.range.start;
    final slices = <SourceRange>[];
    for (final p in lead ? r.pipes.skip(1) : r.pipes) {
      slices.add(SourceRange(start, p.start));
      start = p.end;
    }
    if (start < r.range.end) slices.add(SourceRange(start, r.range.end));
    return slices;
  }

  /// The cell holding [offset] (in the block's source), and where it falls in that cell's
  /// text: row 0 is the header (the delimiter row counts as the header's); an offset in a
  /// line's prefix is its first cell's start, one past a short row's end its last cell's.
  /// Null outside the table's lines.
  ({int row, int column, int offset})? cellAt(int offset) {
    final lines = [
      (0, table.header),
      (0, _delimiterRow()),
      for (var i = 0; i < table.rows.length; i++) (i + 1, table.rows[i]),
    ];
    for (final (row, r) in lines) {
      if (offset < _lineStart(r.range.start) || offset > _lineEnd(r.range.end)) continue;
      final delimiter = identical(r, lines[1].$2);
      var column = 0;
      for (final p in _leadingPipe(r) ? r.pipes.skip(1) : r.pipes) {
        if (p.start < offset) column++;
      }
      final cells = rowAt(row).cells;
      column = column.clamp(0, (cells.isEmpty ? 1 : cells.length) - 1).clamp(0, table.columns - 1);
      if (column >= cells.length) return (row: row, column: column, offset: 0);
      final cell = cells[column];
      final at = delimiter ? cell.length : (offset - cell.start).clamp(0, cell.length);
      return (row: row, column: column, offset: at);
    }
    return null;
  }

  // MARK: Rows and lines

  PipeTableRow _delimiterRow() => splitTableRow(_s, table.delimiter.start, table.delimiter.end)!;

  /// Every line as a row, with what a new cell holds there.
  List<(PipeTableRow, String)> _lines({String header = '', String delimiter = '', String cell = ''}) => [
    (table.header, header),
    (_delimiterRow(), delimiter),
    for (final r in table.rows) (r, cell),
  ];

  bool _leadingPipe(PipeTableRow r) => r.pipes.isNotEmpty && r.pipes.first.start == r.range.start;

  bool _trailingPipe(PipeTableRow r) => r.pipes.isNotEmpty && r.pipes.last.end == r.range.end;

  TextEdit? _insertCell(PipeTableRow r, int column, String content) {
    final lead = _leadingPipe(r);
    if (column > r.cells.length) return null; // a short row stays short
    if (!lead && column == 0) return TextEdit(SourceRange.at(r.range.start), '|$content| ');
    final before = lead ? column : column - 1; // the pipe the new cell follows
    if (before < r.pipes.length) {
      return TextEdit(
        SourceRange.at(r.pipes[before].end),
        ' ${content.trim()} |'.replaceFirst('  |', '   |'),
      );
    }
    return TextEdit(SourceRange.at(r.range.end), ' | ${content.trim()}');
  }

  TextEdit? _deleteCell(PipeTableRow r, int column) {
    if (column >= r.cells.length) return null;
    final lead = _leadingPipe(r);
    final cells = r.cells, pipes = r.pipes;
    if (lead) {
      if (column == 0 && pipes.length < 2) return TextEdit(SourceRange(pipes[0].end, r.range.end), '');
      if (column + 1 < pipes.length) {
        return TextEdit(SourceRange(pipes[column].end, pipes[column + 1].end), '');
      }
      return TextEdit(SourceRange(cells[column - 1].end, r.range.end), '');
    }
    if (column == 0) {
      return TextEdit(SourceRange(r.range.start, skipSpaces(_s, pipes.first.end, r.range.end)), '');
    }
    if (column < pipes.length) return TextEdit(SourceRange(pipes[column - 1].start, pipes[column].start), '');
    return TextEdit(SourceRange(cells[column - 1].end, r.range.end), '');
  }

  int _lineStart(int offset) => offset == 0 ? 0 : _s.lastIndexOf('\n', offset - 1) + 1;

  /// The end of [offset]'s line (before its `\r\n` or `\n`).
  int _lineEnd(int offset) {
    final nl = _s.indexOf('\n', offset);
    if (nl < 0) return _s.length;
    return nl > 0 && _s.codeUnitAt(nl - 1) == 0x0D ? nl - 1 : nl;
  }
}

/// [text] with its unescaped `|` escaped (a cell's pipes).
String escapeTablePipes(String text) {
  final out = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final c = text.codeUnitAt(i);
    if (c == backslash && i + 1 < text.length) {
      out.write(text.substring(i, i + 2));
      i++;
      continue;
    }
    out.write(c == pipe ? r'\|' : text[i]);
  }
  return out.toString();
}
