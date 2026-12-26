import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/painting.dart';

import 'package:xterm/src/core/graphemes.dart';
import 'package:xterm/src/ui/palette_builder.dart';
import 'package:xterm/src/ui/paragraph_cache.dart';
import 'package:xterm/xterm.dart';

/// Encapsulates the logic for painting various terminal elements.
class TerminalPainter {
  TerminalPainter({
    required TerminalTheme theme,
    required TerminalStyle textStyle,
    required TextScaler textScaler,
  })  : _textStyle = textStyle,
        _theme = theme,
        _textScaler = textScaler;

  /// A lookup table from terminal colors to Flutter colors.
  late var _colorPalette = PaletteBuilder(_theme).build();

  /// Size of each character in the terminal.
  late var _cellSize = _measureCharSize();

  /// The cached for cells in the terminal. Should be cleared when the same
  /// cell no longer produces the same visual output. For example, when
  /// [_textStyle] is changed, or when the system font changes.
  final _paragraphCache = ParagraphCache(10240);

  TerminalStyle get textStyle => _textStyle;
  TerminalStyle _textStyle;
  set textStyle(TerminalStyle value) {
    if (value == _textStyle) return;
    _textStyle = value;
    _cellSize = _measureCharSize();
    _paragraphCache.clear();
  }

  TextScaler get textScaler => _textScaler;
  TextScaler _textScaler = TextScaler.linear(1.0);
  set textScaler(TextScaler value) {
    if (value == _textScaler) return;
    _textScaler = value;
    _cellSize = _measureCharSize();
    _paragraphCache.clear();
  }

  TerminalTheme get theme => _theme;
  TerminalTheme _theme;
  set theme(TerminalTheme value) {
    if (value == _theme) return;
    _theme = value;
    _colorPalette = PaletteBuilder(value).build();
    _paragraphCache.clear();
  }

  Size _measureCharSize() {
    const test = 'mmmmmmmmmm';

    final textStyle = _textStyle.toTextStyle();
    final builder = ParagraphBuilder(textStyle.getParagraphStyle());
    builder.pushStyle(
      textStyle.getTextStyle(textScaler: _textScaler),
    );
    builder.addText(test);

    final paragraph = builder.build();
    paragraph.layout(ParagraphConstraints(width: double.infinity));

    final result = Size(
      paragraph.maxIntrinsicWidth / test.length,
      paragraph.height,
    );

    _baseline = paragraph.alphabeticBaseline;
    paragraph.dispose();
    return result;
  }

  /// Where the characters stand in a row, the font's own: a character from
  /// another font is moved to it.
  var _baseline = 0.0;

  /// The screen's pixels to one of ours: lines and edges go on whole ones.
  double devicePixelRatio = 1;

  double _toPixel(double value) =>
      (value * devicePixelRatio).roundToDouble() / devicePixelRatio;

  /// A thin line's thickness.
  double get _hairline => math.max(1, devicePixelRatio.floor()) / devicePixelRatio;

  /// The size of each character in the terminal.
  Size get cellSize => _cellSize;

  /// When the set of font available to the system changes, call this method to
  /// clear cached state related to font rendering.
  void clearFontCache() {
    _cellSize = _measureCharSize();
    _paragraphCache.clear();
  }

  /// Paints the cursor based on the current cursor type, over [cell] (the one it
  /// is on): a block shows its character in the background's colour.
  void paintCursor(
    Canvas canvas,
    Offset offset, {
    required TerminalCursorType cursorType,
    bool hasFocus = true,
    CellData? cell,
  }) {
    final wide = cell != null && cell.content >> CellContent.widthShift == 2;
    final box = offset & Size(_cellSize.width * (wide ? 2 : 1), _cellSize.height);
    final paint = Paint()..color = _theme.cursor;

    if (!hasFocus) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = _hairline;
      canvas.drawRect(box.deflate(_hairline / 2), paint);
      return;
    }

    switch (cursorType) {
      case TerminalCursorType.block:
        canvas.drawRect(box, paint);
        if (cell != null) {
          paintCellForeground(canvas, offset, cell, color: _theme.background);
        }
      case TerminalCursorType.underline:
        canvas.drawRect(
          Rect.fromLTRB(
              box.left, box.bottom - 2 * _hairline, box.right, box.bottom),
          paint,
        );
      case TerminalCursorType.verticalBar:
        canvas.drawRect(
          Rect.fromLTWH(box.left, box.top, 2 * _hairline, box.height),
          paint,
        );
    }
  }

  @pragma('vm:prefer-inline')
  void paintHighlight(Canvas canvas, Offset offset, int length, Color color) {
    final endOffset =
        offset.translate(length * _cellSize.width, _cellSize.height);

    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;

    canvas.drawRect(
      Rect.fromPoints(offset, endOffset),
      paint,
    );
  }

  /// Paints the backgrounds of [line] at [offset], its cells of one colour as
  /// one piece. Every row's go first: a character may reach into the next row.
  void paintLineBackground(Canvas canvas, Offset offset, BufferLine line) {
    final cellData = CellData.empty();
    Color? color;
    var start = 0;

    void paint(int end) {
      if (color != null) {
        canvas.drawRect(
          Rect.fromLTWH(
            offset.dx + start * _cellSize.width,
            offset.dy,
            (end - start) * _cellSize.width,
            _cellSize.height,
          ),
          Paint()
            ..color = color
            ..isAntiAlias = false,
        );
      }
      start = end;
    }

    for (var i = 0; i < line.length; i++) {
      line.getCellData(i, cellData);
      final next = _backgroundOf(cellData);
      if (next != color) {
        paint(i);
        color = next;
      }
    }
    paint(line.length);
  }

  /// Paints the characters of [line] to [canvas] at [offset], the top left
  /// corner of the line.
  void paintLine(Canvas canvas, Offset offset, BufferLine line) {
    final cellData = CellData.empty();

    for (var i = 0; i < line.length; i++) {
      line.getCellData(i, cellData);
      paintCellForeground(
          canvas, offset.translate(i * _cellSize.width, 0), cellData);
      if (cellData.content >> CellContent.widthShift == 2) i++;
    }
  }

  /// Paints the character in the cell represented by [cellData] to [canvas] at
  /// [offset], in [color] instead of its own when given.
  void paintCellForeground(Canvas canvas, Offset offset, CellData cellData,
      {Color? color}) {
    final charCode = cellData.content & CellContent.codepointMask;
    if (charCode == 0) return;

    final cellFlags = cellData.flags;
    if (cellFlags & CellFlags.invisible != 0) return;

    final width =
        _cellSize.width * (cellData.content >> CellContent.widthShift == 2 ? 2 : 1);

    if (charCode != 0x20) {
      final key = (
        color == null ? cellData.foreground : ~color.toARGB32(),
        cellFlags & CellFlags.inverse == 0 ? 0 : cellData.background,
        cellFlags,
        cellData.content,
      );
      final paragraph = _paragraphCache.getLayoutFromCache(key) ??
          _paragraphCache.performAndCacheLayout(
            Graphemes.textOf(charCode),
            _textStyle.toTextStyle(
              color: color ?? _foregroundOf(cellData),
              bold: cellFlags & CellFlags.bold != 0,
              italic: cellFlags & CellFlags.italic != 0,
            ),
            _textScaler,
            key,
          );

      // Another font's character (an emoji, a symbol) may be wider than its
      // cells: it is made to fit rather than run into the next one.
      final drawn = paragraph.maxIntrinsicWidth;
      final drop = _toPixel(_baseline - paragraph.alphabeticBaseline);
      if (drawn > width + 0.5) {
        final scale = width / drawn;
        canvas
          ..save()
          ..translate(offset.dx, offset.dy + _baseline)
          ..scale(scale)
          ..drawParagraph(paragraph, Offset(0, -paragraph.alphabeticBaseline))
          ..restore();
      } else {
        canvas.drawParagraph(paragraph, offset.translate(0, drop));
      }
    }

    if (cellFlags & (CellFlags.underline | CellFlags.strikethrough) == 0) return;
    final paint = Paint()..color = color ?? _foregroundOf(cellData);
    void line(double y) => canvas.drawRect(
        Rect.fromLTWH(offset.dx, offset.dy + _toPixel(y), width, _hairline),
        paint);
    if (cellFlags & CellFlags.underline != 0) {
      line(math.min(_baseline + 2 * _hairline, _cellSize.height - _hairline));
    }
    if (cellFlags & CellFlags.strikethrough != 0) {
      line(_baseline - _cellSize.height * 0.2);
    }
  }

  /// The colour a cell's character is drawn in.
  Color _foregroundOf(CellData cellData) {
    final color = cellData.flags & CellFlags.inverse == 0
        ? resolveForegroundColor(cellData.foreground)
        : resolveBackgroundColor(cellData.background);
    return cellData.flags & CellFlags.faint == 0
        ? color
        : color.withValues(alpha: color.a * 0.5);
  }

  /// The colour behind a cell; null for the terminal's own.
  Color? _backgroundOf(CellData cellData) {
    if (cellData.flags & CellFlags.inverse != 0) {
      return resolveForegroundColor(cellData.foreground);
    }
    return cellData.background & CellColor.typeMask == CellColor.normal
        ? null
        : resolveBackgroundColor(cellData.background);
  }

  /// Get the effective foreground color for a cell from information encoded in
  /// [cellColor].
  @pragma('vm:prefer-inline')
  Color resolveForegroundColor(int cellColor) {
    final colorType = cellColor & CellColor.typeMask;
    final colorValue = cellColor & CellColor.valueMask;

    switch (colorType) {
      case CellColor.normal:
        return _theme.foreground;
      case CellColor.named:
      case CellColor.palette:
        return _colorPalette[colorValue];
      case CellColor.rgb:
      default:
        return Color(colorValue | 0xFF000000);
    }
  }

  /// Get the effective background color for a cell from information encoded in
  /// [cellColor].
  @pragma('vm:prefer-inline')
  Color resolveBackgroundColor(int cellColor) {
    final colorType = cellColor & CellColor.typeMask;
    final colorValue = cellColor & CellColor.valueMask;

    switch (colorType) {
      case CellColor.normal:
        return _theme.background;
      case CellColor.named:
      case CellColor.palette:
        return _colorPalette[colorValue];
      case CellColor.rgb:
      default:
        return Color(colorValue | 0xFF000000);
    }
  }
}
