import 'dart:math' show min;

import 'package:xterm/src/core/buffer/line.dart';
import 'package:xterm/src/utils/circular_buffer.dart';

/// Wraps [lines] again for [newWidth], as xterm.js does: lines that were one
/// wrapped line are joined and cut anew, the others only get the new width.
/// The line the cursor is in ([cursorLine]) keeps its rows, cut or lengthened:
/// its program (a shell, its prompt) draws it again itself and counts on them.
///
/// Returns the new lines and where [cursorLine] is among them.
({List<BufferLine> lines, int cursorLine}) reflow(
  IndexAwareCircularBuffer<BufferLine> lines,
  int oldWidth,
  int newWidth, {
  int cursorLine = -1,
}) {
  final result = <BufferLine>[];
  var newCursorLine = cursorLine;

  for (var start = 0; start < lines.length;) {
    var end = start + 1;
    while (end < lines.length && lines[end].isWrapped) {
      end++;
    }

    if (cursorLine >= start && cursorLine < end) {
      newCursorLine = result.length + cursorLine - start;
      for (var i = start; i < end; i++) {
        result.add(lines[i]..resize(newWidth));
      }
    } else if (end == start + 1 &&
        lines[start].getTrimmedLength(oldWidth) <= newWidth) {
      result.add(lines[start]..resize(newWidth));
    } else {
      final wrapped = [for (var i = start; i < end; i++) lines[i]];
      result.addAll(_wrapAgain(wrapped, oldWidth, newWidth));
    }

    start = end;
  }

  return (lines: result, cursorLine: newCursorLine);
}

/// One wrapped line's rows ([rows], [oldWidth] wide) cut anew at [newWidth].
/// Anchors go with their cells.
List<BufferLine> _wrapAgain(List<BufferLine> rows, int oldWidth, int newWidth) {
  var target = BufferLine(newWidth, isWrapped: rows.first.isWrapped);
  var column = 0;
  final result = [target];

  void nextRow() {
    target = BufferLine(newWidth, isWrapped: true);
    column = 0;
    result.add(target);
  }

  for (var i = 0; i < rows.length; i++) {
    final row = rows[i];
    final length = _contentLength(rows, i, oldWidth);
    final anchors = row.anchors.toList();

    for (var from = 0; from < length;) {
      if (column >= newWidth) nextRow();

      var count = min(length - from, newWidth - column);
      // A wide character doesn't fit in the last cell: it starts the next row.
      if (column + count == newWidth && row.getWidth(from + count - 1) == 2) {
        if (count > 1 || column > 0) count--;
        if (count == 0) {
          column = newWidth;
          continue;
        }
        target.copyCells(row, from, column, count);
        _moveAnchors(anchors, from, from + count, target, column);
        from += count;
        column = newWidth;
        continue;
      }

      target.copyCells(row, from, column, count);
      _moveAnchors(anchors, from, from + count, target, column);
      from += count;
      column += count;
    }

    // Anchors past the content stay right after it.
    for (final anchor in anchors) {
      if (anchor.x >= length && anchor.line == row) {
        anchor.reparent(target, min(column, newWidth));
      }
    }
  }

  return result;
}

void _moveAnchors(
  List<CellAnchor> anchors,
  int from,
  int to,
  BufferLine target,
  int column,
) {
  for (final anchor in anchors) {
    if (anchor.line != target && anchor.x >= from && anchor.x < to) {
      anchor.reparent(target, column + anchor.x - from);
    }
  }
}

/// How many cells of row [i] belong to its wrapped line: all of it, but the
/// last row's content only, and not the cell left empty before a wide
/// character that didn't fit there.
int _contentLength(List<BufferLine> rows, int i, int width) {
  if (i == rows.length - 1) return rows[i].getTrimmedLength(width);
  final leftEmpty = rows[i].getContent(width - 1) == 0 &&
      (width < 2 || rows[i].getWidth(width - 2) != 2);
  return leftEmpty && rows[i + 1].getWidth(0) == 2 ? width - 1 : width;
}
