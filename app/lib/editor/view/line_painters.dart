import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import 'block_display.dart';
import 'editor_styles.dart';

/// A block's laid-out text, for the painters.
abstract interface class PaintedLine {
  RenderParagraph? get paragraph;
  BlockDisplay? get display;
}

/// The selection inside a block, drawn under its text (internal EDITOR §4: our own selection, so it
/// simply spans blocks).
class SelectionPainter extends CustomPainter {
  SelectionPainter(this.line, this.range, this.color);

  final PaintedLine line;
  final FieldRange range;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = line.paragraph;
    final display = line.display;
    if (p == null || display == null) return;
    final from = display.toDisplay(range.from), to = display.toDisplay(range.to);
    final paint = Paint()..color = color;
    for (final box in p.getBoxesForSelection(TextSelection(baseOffset: from, extentOffset: to))) {
      canvas.drawRect(box.toRect(), paint);
    }
    if (range.pastEnd) {
      final position = TextPosition(offset: to);
      final o = p.getOffsetForCaret(position, Rect.zero);
      final h = p.getFullHeightForCaret(position);
      canvas.drawRect(Rect.fromLTRB(o.dx, o.dy, size.width, o.dy + h), paint);
    }
  }

  @override
  bool shouldRepaint(SelectionPainter old) => true;
}

/// The matches of the page's find in a block, under its text (and its selection). The one shown is
/// painted last, strong and with a line round it, and grows with `BlockFound.pop`.
class FoundPainter extends CustomPainter {
  FoundPainter(this.line, this.found, this.styles) : super(repaint: found.current < 0 ? null : found.pop);

  final PaintedLine line;
  final BlockFound found;
  final EditorStyles styles;

  /// The room round the words, and how much further the one shown grows.
  static const _around = 1.0, _aroundShown = 2.0, _grows = 7.0;

  @override
  void paint(Canvas canvas, Size size) {
    final p = line.paragraph;
    final display = line.display;
    if (p == null || display == null) return;
    void mark(int i, double around, Iterable<Paint> paints) {
      final r = found.ranges[i], from = display.toDisplay(r.from), to = display.toDisplay(r.to);
      if (to <= from) return;
      final corner = styles.foundCorner;
      for (final box in p.getBoxesForSelection(TextSelection(baseOffset: from, extentOffset: to))) {
        final shape = RRect.fromRectAndRadius(box.toRect().inflate(around), corner);
        for (final paint in paints) {
          canvas.drawRRect(shape, paint);
        }
      }
    }

    final other = Paint()..color = styles.found;
    for (var i = 0; i < found.ranges.length; i++) {
      if (i != found.current) mark(i, _around, [other]);
    }
    if (found.current < 0) return;
    mark(found.current, _aroundShown + _grows * found.pop.value, [
      Paint()..color = styles.foundCurrent,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = styles.foundEdge,
    ]);
  }

  @override
  bool shouldRepaint(FoundPainter old) => true;
}

/// The caret, blinking with [visible].
class CaretPainter extends CustomPainter {
  CaretPainter(this.line, this.caret, this.visible, this.color, {required this.width, this.least = 0})
    : super(repaint: visible);

  final PaintedLine line;
  final int caret;
  final ValueListenable<bool> visible;
  final Color color;
  final double width;

  /// The least height it is drawn at, over and under a lower line (an empty one's).
  final double least;

  @override
  void paint(Canvas canvas, Size size) {
    if (!visible.value) return;
    final p = line.paragraph;
    final display = line.display;
    if (p == null || display == null) return;
    final position = TextPosition(offset: display.toDisplay(caret));
    final o = p.getOffsetForCaret(position, Rect.zero);
    final full = p.getFullHeightForCaret(position), h = math.max(full, least);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(o.dx - width / 2, o.dy - (h - full) / 2, width, h),
        Radius.circular(width / 2),
      ),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(CaretPainter old) => true;
}

/// The ends of the line the caret at [offset] is on as [line] laid it out, in the text's offsets (at
/// most [length]); null while it isn't laid out.
(int, int)? laidLineOf(PaintedLine line, int offset, int length) {
  final p = line.paragraph, d = line.display;
  if (p == null || d == null) return null;
  final position = TextPosition(offset: d.toDisplay(offset.clamp(0, length)));
  final y = p.getOffsetForCaret(position, Rect.zero).dy + p.getFullHeightForCaret(position) / 2;
  int at(double x) => d.toField(p.getPositionForOffset(Offset(x, y)).offset).clamp(0, length);
  final left = at(-1), right = at(p.size.width + 1);
  return left < right ? (left, right) : (right, left); // written right to left: the other way round
}
