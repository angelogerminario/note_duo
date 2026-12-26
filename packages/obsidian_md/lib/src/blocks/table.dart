import '../chars.dart';
import '../source_range.dart';
import 'source_block.dart';

enum TableAlignment { none, left, center, right }

/// One row of a pipe table: trimmed cell ranges and the pipes between them.
final class PipeTableRow {
  const PipeTableRow(this.cells, this.pipes, this.range);

  /// Cell contents without surrounding spaces. A row may have fewer cells than columns.
  final List<SourceRange> cells;
  final List<SourceRange> pipes;

  /// The row without indent and trailing spaces.
  final SourceRange range;
}

/// A [BlockKind.table] block read as rows and cells. Ranges are in the block's source.
final class PipeTable {
  const PipeTable(this.alignments, this.header, this.delimiter, this.rows);

  final List<TableAlignment> alignments;
  final PipeTableRow header;

  /// The `| --- | :-: |` line.
  final SourceRange delimiter;

  /// Body rows, cells cut to the column count.
  final List<PipeTableRow> rows;

  int get columns => alignments.length;
}

/// Splits `s[start, end)` at unescaped pipes. Null when the line has no pipe.
PipeTableRow? splitTableRow(String s, int start, int end) {
  final p = skipSpaces(s, start, end);
  final e = trimEnd(s, p, end);
  if (p >= e) return null;
  final pipes = <SourceRange>[];
  final cells = <SourceRange>[];
  var cellStart = p;
  if (s.codeUnitAt(p) == pipe) {
    pipes.add(SourceRange(p, p + 1));
    cellStart = p + 1;
  }
  var q = cellStart;
  while (q < e) {
    final c = s.codeUnitAt(q);
    if (c == backslash && q + 1 < e) {
      q += 2;
      continue;
    }
    if (c == pipe) {
      cells.add(_trimmed(s, cellStart, q));
      pipes.add(SourceRange(q, q + 1));
      cellStart = q + 1;
    }
    q++;
  }
  if (pipes.isEmpty) return null;
  if (pipes.last.end != e) cells.add(_trimmed(s, cellStart, e));
  return PipeTableRow(cells, pipes, SourceRange(p, e));
}

SourceRange _trimmed(String s, int a, int b) {
  a = skipSpaces(s, a, b);
  return SourceRange(a, trimEnd(s, a, b));
}

/// Alignments of a delimiter row (`| :-- | :-: | --: |`), or null if `s[start, end)` isn't one.
List<TableAlignment>? tableDelimiterRow(String s, int start, int end) {
  final p = skipSpaces(s, start, end);
  if (p >= end || !const [pipe, colon, minus].contains(s.codeUnitAt(p))) return null;
  final row = splitTableRow(s, start, end);
  if (row == null || row.cells.isEmpty) return null;
  final aligns = <TableAlignment>[];
  for (final cell in row.cells) {
    var a = cell.start, b = cell.end;
    if (a >= b) return null;
    final left = s.codeUnitAt(a) == colon;
    if (left) a++;
    final right = b > a && s.codeUnitAt(b - 1) == colon;
    if (right) b--;
    if (a >= b) return null;
    for (var k = a; k < b; k++) {
      if (s.codeUnitAt(k) != minus) return null;
    }
    aligns.add(
      left && right
          ? TableAlignment.center
          : left
          ? TableAlignment.left
          : right
          ? TableAlignment.right
          : TableAlignment.none,
    );
  }
  return aligns;
}

/// Whether `header` + `delimiter` lines start a table: a delimiter row with as many cells as
/// the header.
bool isTableStart(String header, String delimiter) {
  final aligns = tableDelimiterRow(delimiter, 0, delimiter.length);
  final head = aligns == null ? null : splitTableRow(header, 0, header.length);
  return head != null && head.cells.length == aligns!.length;
}

/// Rows and cells of a table block (quote markers skipped). Null if it isn't a table.
PipeTable? parseTable(SourceBlock block) {
  if (block.kind != BlockKind.table) return null;
  final s = block.source;
  final lines = block.innerLines();
  if (lines.length < 2) return null;
  final aligns = tableDelimiterRow(s, lines[1].start, lines[1].end);
  final header = splitTableRow(s, lines[0].start, lines[0].end);
  if (aligns == null || header == null) return null;
  PipeTableRow cut(PipeTableRow r) =>
      r.cells.length <= aligns.length ? r : PipeTableRow(r.cells.sublist(0, aligns.length), r.pipes, r.range);
  final delimiterStart = skipSpaces(s, lines[1].start, lines[1].end);
  return PipeTable(
    aligns,
    cut(header),
    SourceRange(delimiterStart, trimEnd(s, delimiterStart, lines[1].end)),
    [
      for (final line in lines.skip(2))
        if (splitTableRow(s, line.start, line.end) case final row?) cut(row),
    ],
  );
}
