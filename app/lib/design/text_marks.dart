import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// What a note's inline marks have behind them: a highlight and a tag a tint, code and a key
/// (`<kbd>`) an outline.
enum TextMark { highlight, tag, code, key }

/// A mark on a text: the range `[from, to)` of what the text shows, and its font size.
@immutable
class MarkedRange {
  const MarkedRange(this.from, this.to, this.mark, this.fontSize);

  final int from, to;
  final TextMark mark;
  final double fontSize;

  MarkedRange shifted(int by) => MarkedRange(from + by, to + by, mark, fontSize);

  @override
  bool operator ==(Object other) =>
      other is MarkedRange &&
      other.from == from &&
      other.to == to &&
      other.mark == mark &&
      other.fontSize == fontSize;

  @override
  int get hashCode => Object.hash(from, to, mark, fontSize);
}

/// The marks' looks in a theme.
@immutable
class TextMarkLooks {
  TextMarkLooks(DuoTokens tokens)
    : highlight = tokens.highlight,
      tag = tokens.tag,
      outline = tokens.ui.input,
      highlightCorner = tokens.cornerAt(4),
      codeCorner = tokens.cornerAt(5),
      roundness = tokens.roundness.clamp(0.0, 1.0);

  /// Behind `==highlight==` and a tag; round code and a key.
  final Color highlight, tag, outline;
  final Radius highlightCorner, codeCorner;

  /// How round a tag's pill is: a capsule at 1, square at 0.
  final double roundness;

  @override
  bool operator ==(Object other) =>
      other is TextMarkLooks &&
      other.highlight == highlight &&
      other.tag == tag &&
      other.outline == outline &&
      other.highlightCorner == highlightCorner &&
      other.codeCorner == codeCorner &&
      other.roundness == roundness;

  @override
  int get hashCode => Object.hash(highlight, tag, outline, highlightCorner, codeCorner, roundness);
}

/// Paints [marks] behind the text of [child] (a `Text`), a rounded box on each line a mark is on,
/// shorter than the line: marks on neighbouring lines stay apart. Only paint: the text lies as it
/// would without.
class MarkedText extends SingleChildRenderObjectWidget {
  const MarkedText({super.key, required this.marks, required this.looks, required Widget super.child});

  final List<MarkedRange> marks;
  final TextMarkLooks looks;

  @override
  RenderMarkedText createRenderObject(BuildContext context) => RenderMarkedText(marks, looks);

  @override
  void updateRenderObject(BuildContext context, RenderMarkedText renderObject) => renderObject
    ..marks = marks
    ..looks = looks;
}

class RenderMarkedText extends RenderProxyBox {
  RenderMarkedText(this._marks, this._looks);

  List<MarkedRange> _marks;
  List<MarkedRange> get marks => _marks;
  set marks(List<MarkedRange> value) {
    if (listEquals(value, _marks)) return;
    _marks = value;
    markNeedsPaint();
  }

  TextMarkLooks _looks;
  set looks(TextMarkLooks value) {
    if (value == _looks) return;
    _looks = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_marks.isNotEmpty) {
      if (_paragraph(this) case final p?) {
        final at = offset + p.localToGlobal(Offset.zero, ancestor: this);
        for (final m in _marks) {
          for (final box in boxesOf(p, m)) {
            _paint(context.canvas, m.mark, box.shift(at));
          }
        }
      }
    }
    super.paint(context, offset);
  }

  static RenderParagraph? _paragraph(RenderObject of) {
    if (of is RenderParagraph) return of;
    RenderParagraph? found;
    of.visitChildren((child) => found ??= _paragraph(child));
    return found;
  }

  /// [mark]'s boxes in [p], one per line it is on.
  @visibleForTesting
  static List<Rect> boxesOf(RenderParagraph p, MarkedRange mark) {
    final lines = <Rect>[];
    for (final box in p.getBoxesForSelection(TextSelection(baseOffset: mark.from, extentOffset: mark.to))) {
      final r = box.toRect();
      if (r.width <= 0) continue;
      final last = lines.lastOrNull;
      if (last != null && (last.center.dy - r.center.dy).abs() < r.height / 2) {
        lines.last = last.expandToInclude(r);
      } else {
        lines.add(r);
      }
    }
    final size = p.textScaler.scale(mark.fontSize);
    return [
      for (final r in lines)
        // Around the letters, which stand a little under their line's middle.
        Rect.fromCenter(
          center: r.center.translate(0, size * 0.04),
          width: r.width + (mark.mark == TextMark.highlight ? size * 0.2 : 0),
          height: size * 1.36,
        ),
    ];
  }

  void _paint(Canvas canvas, TextMark mark, Rect box) {
    switch (mark) {
      case TextMark.highlight:
        canvas.drawRRect(
          RRect.fromRectAndRadius(box, _looks.highlightCorner),
          Paint()..color = _looks.highlight,
        );
      case TextMark.tag:
        final corner = Radius.circular(box.height / 2 * _looks.roundness);
        canvas.drawRRect(RRect.fromRectAndRadius(box, corner), Paint()..color = _looks.tag);
      case TextMark.code || TextMark.key:
        canvas.drawRRect(
          RRect.fromRectAndRadius(box.deflate(0.5), _looks.codeCorner),
          Paint()
            ..color = _looks.outline
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
    }
  }
}
