import 'dart:math' show min;

import 'package:xterm/src/core/buffer/cell_offset.dart';
import 'package:xterm/src/core/buffer/line.dart';
import 'package:xterm/src/core/buffer/range_line.dart';
import 'package:xterm/src/core/buffer/range.dart';
import 'package:xterm/src/core/cell.dart';
import 'package:xterm/src/core/charset.dart';
import 'package:xterm/src/core/cursor.dart';
import 'package:xterm/src/core/graphemes.dart';
import 'package:xterm/src/core/reflow.dart';
import 'package:xterm/src/core/state.dart';
import 'package:xterm/src/utils/circular_buffer.dart';
import 'package:xterm/src/utils/unicode_v11.dart';

class Buffer {
  final TerminalState terminal;

  final int maxLines;

  final bool isAltBuffer;

  /// Characters that break selection when calling [getWordBoundary]. If null,
  /// defaults to [defaultWordSeparators].
  final Set<int>? wordSeparators;

  Buffer(
    this.terminal, {
    required this.maxLines,
    required this.isAltBuffer,
    this.wordSeparators,
  }) {
    for (int i = 0; i < terminal.viewHeight; i++) {
      lines.push(_newEmptyLine());
    }

    resetVerticalMargins();
  }

  int _cursorX = 0;

  int _cursorY = 0;

  late int _marginTop;

  late int _marginBottom;

  var _savedCursorX = 0;

  var _savedCursorY = 0;

  final _savedCursorStyle = CursorStyle();

  final charset = Charset();

  /// Width of the viewport in columns. Also the index of the last column.
  int get viewWidth => terminal.viewWidth;

  /// Height of the viewport in rows. Also the index of the last line.
  int get viewHeight => terminal.viewHeight;

  /// lines of the buffer. the length of [lines] should always be equal or
  /// greater than [viewHeight].
  late final lines = IndexAwareCircularBuffer<BufferLine>(maxLines);

  /// Total number of lines in the buffer. Always equal or greater than
  /// [viewHeight].
  int get height => lines.length;

  /// Horizontal position of the cursor relative to the top-left cornor of the
  /// screen, starting from 0.
  int get cursorX => _cursorX.clamp(0, terminal.viewWidth - 1);

  /// Vertical position of the cursor relative to the top-left cornor of the
  /// screen, starting from 0.
  int get cursorY => _cursorY;

  /// Index of the first line in the scroll region.
  int get marginTop => _marginTop;

  /// Index of the last line in the scroll region.
  int get marginBottom => _marginBottom;

  /// The number of lines above the viewport.
  int get scrollBack => height - viewHeight;

  /// Vertical position of the cursor relative to the top of the buffer,
  /// starting from 0.
  int get absoluteCursorY => _cursorY + scrollBack;

  /// Absolute index of the first line in the scroll region.
  int get absoluteMarginTop => _marginTop + scrollBack;

  /// Absolute index of the last line in the scroll region.
  int get absoluteMarginBottom => _marginBottom + scrollBack;

  /// Writes data to the _terminal. Terminal sequences or special characters are
  /// not interpreted and directly added to the buffer.
  ///
  /// See also: [Terminal.write]
  void write(String text) {
    for (var char in text.runes) {
      writeChar(char);
    }
  }

  /// Writes a single character to the _terminal. Escape sequences or special
  /// characters are not interpreted and directly added to the buffer.
  ///
  /// See also: [Terminal.writeChar]
  void writeChar(int codePoint) {
    codePoint = charset.translate(codePoint);

    final cellWidth = unicodeV11.wcwidth(codePoint);
    if (cellWidth == 0) return _joinToPrevious(codePoint);

    if (_cursorX + cellWidth > viewWidth) {
      if (terminal.autoWrapMode) {
        // A wide character doesn't fit in the last cell: it stays empty.
        if (_cursorX < viewWidth) currentLine.eraseCell(_cursorX, terminal.cursor);
        index();
        _cursorX = 0;
        currentLine.isWrapped = true;
      } else {
        _cursorX = viewWidth - 1;
        if (cellWidth == 2) return;
      }
    }

    final line = currentLine;
    if (terminal.insertMode) {
      line.insertCells(_cursorX, min(cellWidth, viewWidth - _cursorX), terminal.cursor);
    }

    // Written over half of a wide character: the other half goes too.
    if (_cursorX > 0 && line.getWidth(_cursorX - 1) == 2) {
      line.eraseCell(_cursorX - 1, terminal.cursor);
    }
    final end = _cursorX + cellWidth;
    if (end < viewWidth && line.getWidth(end - 1) == 2) {
      line.eraseCell(end, terminal.cursor);
    }

    line.setCell(_cursorX, codePoint, cellWidth, terminal.cursor);
    if (cellWidth == 2 && end <= viewWidth) {
      line.setCell(_cursorX + 1, 0, 0, terminal.cursor);
    }
    _cursorX = min(end, viewWidth);
  }

  /// An accent or another mark that takes no room: it belongs to the character
  /// before it.
  void _joinToPrevious(int mark) {
    final line = currentLine;
    var x = min(_cursorX, viewWidth) - 1;
    if (x > 0 && line.getWidth(x) == 0 && line.getWidth(x - 1) == 2) x--;
    if (x < 0) return;
    final code = line.getCodePoint(x);
    if (code == 0) return;
    final width = line.getWidth(x);
    line.setContent(x, Graphemes.join(code, mark) | width << CellContent.widthShift);
  }

  /// The line at the current cursor position.
  BufferLine get currentLine {
    return lines[absoluteCursorY];
  }

  void backspace() {
    moveCursorX(-1);
  }

  /// Erases the viewport from the cursor position to the end of the buffer,
  /// including the cursor position.
  void eraseDisplayFromCursor() {
    eraseLineFromCursor();

    for (var i = absoluteCursorY + 1; i < height; i++) {
      final line = lines[i];
      line.isWrapped = false;
      line.eraseRange(0, viewWidth, terminal.cursor);
    }
  }

  /// Erases the viewport from the top-left corner to the cursor, including the
  /// cursor.
  void eraseDisplayToCursor() {
    eraseLineToCursor();

    for (var i = 0; i < _cursorY; i++) {
      final line = lines[i + scrollBack];
      line.isWrapped = false;
      line.eraseRange(0, viewWidth, terminal.cursor);
    }

    // The whole line is gone: the next one can't go on from it.
    if (_cursorX + 1 >= viewWidth && _cursorY + 1 < viewHeight) {
      lines[absoluteCursorY + 1].isWrapped = false;
    }
  }

  /// Erases the whole viewport.
  void eraseDisplay() {
    for (var i = 0; i < viewHeight; i++) {
      final line = lines[i + scrollBack];
      line.isWrapped = false;
      line.eraseRange(0, viewWidth, terminal.cursor);
    }
  }

  /// Erases the line from the cursor to the end of the line, including the
  /// cursor position.
  void eraseLineFromCursor() {
    if (_cursorX == 0) currentLine.isWrapped = false;
    currentLine.eraseRange(_cursorX, viewWidth, terminal.cursor);
  }

  /// Erases the line from the start of the line to the cursor, including the
  /// cursor.
  void eraseLineToCursor() {
    currentLine.eraseRange(0, cursorX + 1, terminal.cursor);
  }

  /// Erases the line at the current cursor position.
  void eraseLine() {
    currentLine.isWrapped = false;
    currentLine.eraseRange(0, viewWidth, terminal.cursor);
  }

  /// Erases [count] cells starting at the cursor position.
  void eraseChars(int count) {
    _cursorX = cursorX;
    currentLine.eraseRange(_cursorX, _cursorX + count, terminal.cursor);
  }

  void scrollDown(int lines) {
    for (var i = absoluteMarginBottom; i >= absoluteMarginTop; i--) {
      if (i >= absoluteMarginTop + lines) {
        this.lines[i] = this.lines[i - lines];
      } else {
        this.lines[i] = _newEmptyLine();
      }
    }
  }

  void scrollUp(int lines) {
    for (var i = absoluteMarginTop; i <= absoluteMarginBottom; i++) {
      if (i <= absoluteMarginBottom - lines) {
        this.lines[i] = this.lines[i + lines];
      } else {
        this.lines[i] = _newEmptyLine();
      }
    }
  }

  /// https://vt100.net/docs/vt100-ug/chapter3.html#IND IND – Index
  ///
  /// ESC D
  ///
  /// [index] causes the active position to move downward one line without
  /// changing the column position. If the active position is at the bottom
  /// margin, a scroll up is performed.
  void index() {
    if (_cursorY != _marginBottom) {
      // Below the region's end it stops at the last line, scrolling nothing.
      return moveCursorYFreely(1);
    }
    if (marginTop == 0 && !isAltBuffer) {
      lines.insert(absoluteMarginBottom + 1, _newEmptyLine());
    } else {
      scrollUp(1);
    }
  }

  void lineFeed() {
    _cursorX = cursorX;
    index();
    currentLine.isWrapped = false;
    if (terminal.lineFeedMode) {
      setCursorX(0);
    }
  }

  /// https://terminalguide.namepad.de/seq/a_esc_cm/
  void reverseIndex() {
    _cursorX = cursorX;
    if (_cursorY == _marginTop) {
      scrollDown(1);
    } else {
      moveCursorYFreely(-1);
    }
  }

  void cursorGoForward() {
    _cursorX = min(_cursorX + 1, viewWidth);
  }

  void setCursorX(int cursorX) {
    _cursorX = cursorX.clamp(0, viewWidth - 1);
  }

  void setCursorY(int cursorY) {
    _cursorY = cursorY.clamp(0, viewHeight - 1);
  }

  void moveCursorX(int offset) {
    // From the last cell, when the next character would wrap.
    setCursorX(cursorX + offset);
  }

  /// Moves the cursor up or down, not out of the scroll region it is in.
  void moveCursorY(int offset) {
    _cursorX = cursorX;
    var top = 0, bottom = viewHeight - 1;
    if (_cursorY >= _marginTop) top = _marginTop;
    if (_cursorY <= _marginBottom) bottom = _marginBottom;
    _cursorY = (_cursorY + offset).clamp(top, bottom);
  }

  /// Moves the cursor up or down, the scroll region aside.
  void moveCursorYFreely(int offset) {
    setCursorY(_cursorY + offset);
  }

  /// Places the cursor on [line] of the screen (of the scroll region in origin
  /// mode), in the column it is in.
  void setCursorLine(int line) {
    setCursor(cursorX, line);
  }

  void setCursor(int cursorX, int cursorY) {
    var maxCursorY = viewHeight - 1;

    if (terminal.originMode) {
      cursorY += _marginTop;
      maxCursorY = _marginBottom;
    }

    _cursorX = cursorX.clamp(0, viewWidth - 1);
    _cursorY = cursorY.clamp(0, maxCursorY);
  }

  void moveCursor(int offsetX, int offsetY) {
    moveCursorX(offsetX);
    moveCursorYFreely(offsetY);
  }

  /// Save cursor position, charmap and text attributes.
  void saveCursor() {
    _savedCursorX = _cursorX;
    _savedCursorY = _cursorY;
    _savedCursorStyle.foreground = terminal.cursor.foreground;
    _savedCursorStyle.background = terminal.cursor.background;
    _savedCursorStyle.attrs = terminal.cursor.attrs;
    charset.save();
  }

  /// Restore cursor position, charmap and text attributes.
  void restoreCursor() {
    _cursorX = min(_savedCursorX, viewWidth);
    _cursorY = min(_savedCursorY, viewHeight - 1);
    terminal.cursor.foreground = _savedCursorStyle.foreground;
    terminal.cursor.background = _savedCursorStyle.background;
    terminal.cursor.attrs = _savedCursorStyle.attrs;
    charset.restore();
  }

  /// Sets the vertical scrolling margin to [top] and [bottom].
  /// Both values must be between 0 and [viewHeight] - 1.
  void setVerticalMargins(int top, int bottom) {
    _marginTop = top.clamp(0, viewHeight - 1);
    _marginBottom = bottom.clamp(_marginTop, viewHeight - 1);
  }

  bool get isInVerticalMargin {
    return _cursorY >= _marginTop && _cursorY <= _marginBottom;
  }

  void resetVerticalMargins() {
    setVerticalMargins(0, viewHeight - 1);
  }

  void deleteChars(int count) {
    final start = _cursorX = cursorX;
    count = min(count, viewWidth - start);
    currentLine.removeCells(start, count, terminal.cursor);
  }

  /// Remove all lines above the top of the viewport.
  void clearScrollback() {
    if (height <= viewHeight) {
      return;
    }

    lines.trimStart(scrollBack);
  }

  /// Clears the viewport and scrollback buffer. Then fill with empty lines.
  void clear() {
    lines.clear();
    for (int i = 0; i < viewHeight; i++) {
      lines.push(BufferLine(viewWidth));
    }
  }

  /// Puts the cursor where [other]'s is (a program switched screens).
  void takeCursorOf(Buffer other) {
    _cursorX = other._cursorX;
    _cursorY = other._cursorY;
  }

  /// As new: empty, the cursor at the top, no saved cursor, no scroll region.
  void reset() {
    clear();
    _cursorX = _cursorY = _savedCursorX = _savedCursorY = 0;
    _savedCursorStyle.reset();
    charset.reset();
    resetVerticalMargins();
  }

  void insertBlankChars(int count) {
    _cursorX = cursorX;
    currentLine.insertCells(_cursorX, min(count, viewWidth - _cursorX), terminal.cursor);
  }

  void insertLines(int count) {
    if (!isInVerticalMargin) {
      return;
    }

    setCursorX(0);

    // Number of lines from the cursor to the bottom of the scrollable region
    // including the cursor itself.
    final linesBelow = absoluteMarginBottom - absoluteCursorY + 1;

    // Number of empty lines to insert.
    final linesToInsert = min(count, linesBelow);

    // Number of lines to move up.
    final linesToMove = linesBelow - linesToInsert;

    for (var i = 0; i < linesToMove; i++) {
      final index = absoluteMarginBottom - i;
      lines[index] = lines.swap(index - linesToInsert, _newEmptyLine());
    }

    for (var i = linesToMove; i < linesToInsert; i++) {
      lines[absoluteCursorY + i] = _newEmptyLine();
    }
  }

  /// Remove [count] lines starting at the current cursor position. Lines below
  /// the removed lines are shifted up. This only affects the scrollable region.
  /// Lines outside the scrollable region are not affected.
  void deleteLines(int count) {
    if (!isInVerticalMargin) {
      return;
    }

    setCursorX(0);

    count = min(count, absoluteMarginBottom - absoluteCursorY + 1);

    final linesToMove = absoluteMarginBottom - absoluteCursorY + 1 - count;

    for (var i = 0; i < linesToMove; i++) {
      final index = absoluteCursorY + i;
      lines[index] = lines[index + count];
    }

    for (var i = 0; i < count; i++) {
      lines[absoluteMarginBottom - i] = _newEmptyLine();
    }
  }

  /// Gives the buffer a new size, as xterm.js does: the text wraps again for
  /// the new width (not on the alternate screen: its program draws it again),
  /// and the cursor stays with the text it was in.
  void resize(int oldWidth, int oldHeight, int newWidth, int newHeight) {
    var top = lines.length - oldHeight;
    var y = _cursorY.clamp(0, oldHeight - 1);
    final cursorLine = top + y;

    // The saved cursor stays with its text too.
    final saved = lines[(top + _savedCursorY).clamp(0, lines.length - 1)]
        .createAnchor(min(_savedCursorX, oldWidth));

    // 1. The height: a taller screen shows more of the scrollback when the
    // cursor is on its last line, else it gets empty lines; a shorter one
    // loses the lines under the cursor, then scrolls.
    for (var rows = oldHeight; rows < newHeight; rows++) {
      if (top > 0 && lines.length <= cursorLine + 1) {
        top--;
        y++;
      } else {
        lines.push(BufferLine(oldWidth));
        // Full: the first line went instead.
        top = min(top, lines.length - rows - 1);
      }
    }
    for (var rows = oldHeight; rows > newHeight; rows--) {
      if (lines.length > top + y + 1) {
        lines.pop();
      } else {
        top++;
        y--;
      }
    }

    // 2. The width.
    if (newWidth != oldWidth) {
      if (terminal.reflowEnabled && !isAltBuffer) {
        final wrapped =
            reflow(lines, oldWidth, newWidth, cursorLine: top + y);
        final moved = wrapped.cursorLine - (top + y);

        // More lines over the cursor: down the screen while it has room, then
        // into the scrollback. Fewer: the other way.
        if (top > 0) {
          top += moved;
        } else {
          y += moved;
        }
        if (y > newHeight - 1) {
          top += y - (newHeight - 1);
          y = newHeight - 1;
        } else if (top < 0) {
          y += top;
          top = 0;
        }

        final result = wrapped.lines;
        while (result.length > top + newHeight) {
          if (result.last.getTrimmedLength() == 0 || y == 0) {
            result.removeLast();
          } else {
            // Text under the cursor: the screen scrolls rather than lose it.
            top++;
            y--;
          }
        }
        while (result.length < top + newHeight) {
          result.add(BufferLine(newWidth));
        }
        lines.replaceWith(result);
      } else {
        lines.forEach((item) => item.resize(newWidth));
      }
    }

    if (isAltBuffer) lines.trimStart(lines.length - newHeight);

    _cursorX = min(_cursorX, newWidth - 1);
    _cursorY = y.clamp(0, newHeight - 1);
    if (saved.attached) {
      _savedCursorX = min(saved.x, newWidth - 1);
      _savedCursorY =
          (saved.y - (lines.length - newHeight)).clamp(0, newHeight - 1);
    } else {
      _savedCursorY = min(_savedCursorY, newHeight - 1);
    }
    saved.dispose();
  }

  /// Create a new [CellAnchor] at the specified [x] and [y] coordinates.
  CellAnchor createAnchor(int x, int y) {
    return lines[y].createAnchor(x);
  }

  /// Create a new [CellAnchor] at the specified [x] and [y] coordinates.
  CellAnchor createAnchorFromOffset(CellOffset offset) {
    return lines[offset.y].createAnchor(offset.x);
  }

  CellAnchor createAnchorFromCursor() {
    return createAnchor(cursorX, absoluteCursorY);
  }

  /// A new empty line, in the background colour programs draw in now.
  BufferLine _newEmptyLine() {
    final line = BufferLine(viewWidth);
    final style = terminal.cursor;
    if (style.background != 0) {
      for (var i = 0; i < viewWidth; i++) {
        line.setBackground(i, style.background);
      }
    }
    return line;
  }

  static final defaultWordSeparators = <int>{
    0,
    r' '.codeUnitAt(0),
    r'.'.codeUnitAt(0),
    r':'.codeUnitAt(0),
    r'-'.codeUnitAt(0),
    r'\'.codeUnitAt(0),
    r'"'.codeUnitAt(0),
    r'*'.codeUnitAt(0),
    r'+'.codeUnitAt(0),
    r'/'.codeUnitAt(0),
    r'\'.codeUnitAt(0),
  };

  BufferRangeLine? getWordBoundary(CellOffset position) {
    var separators = wordSeparators ?? defaultWordSeparators;
    if (position.y >= lines.length) {
      return null;
    }

    var line = lines[position.y];
    var start = position.x;
    var end = position.x;

    do {
      if (start == 0) {
        break;
      }
      final char = line.getCodePoint(start - 1);
      if (separators.contains(char)) {
        break;
      }
      start--;
    } while (true);

    do {
      if (end >= viewWidth) {
        break;
      }
      final char = line.getCodePoint(end);
      if (separators.contains(char)) {
        break;
      }
      end++;
    } while (true);

    if (start == end) {
      return null;
    }

    return BufferRangeLine(
      CellOffset(start, position.y),
      CellOffset(end, position.y),
    );
  }

  /// Get the plain text content of the buffer including the scrollback.
  /// Accepts an optional [range] to get a specific part of the buffer.
  String getText([BufferRange? range]) {
    range ??= BufferRangeLine(
      CellOffset(0, 0),
      CellOffset(viewWidth - 1, height - 1),
    );

    range = range.normalized;

    final builder = StringBuffer();

    for (var segment in range.toSegments()) {
      if (segment.line < 0 || segment.line >= height) {
        continue;
      }
      final line = lines[segment.line];
      if (!(segment.line == range.begin.y ||
          segment.line == 0 ||
          line.isWrapped)) {
        builder.write("\n");
      }
      builder.write(line.getText(segment.start, segment.end));
    }

    return builder.toString();
  }

  /// Returns a debug representation of the buffer.
  @override
  String toString() {
    final builder = StringBuffer();
    final lineNumberLength = lines.length.toString().length;

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];

      builder.write('${i.toString().padLeft(lineNumberLength)}: |${lines[i]}|');

      if (line.isWrapped) {
        builder.write(' (⏎)');
      }

      builder.write('\n');
    }

    return builder.toString();
  }
}
