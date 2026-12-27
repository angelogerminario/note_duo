import 'package:duo_ui/duo_ui.dart' show Motion;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'anchored_sliver.dart';
import 'block_line.dart' show BlockLineState;
import 'line_painters.dart';

/// Where the caret stands: `rect` in `box`'s own coordinates; `clip`: what shows the text when it
/// scrolls on its own (a wide table).
typedef CaretPlace = ({RenderBox box, Rect rect, RenderBox? clip});

/// The place [caret] has in [line]'s paragraph, [width] wide and as high as its line of text (or
/// [height]); null while it isn't laid out.
CaretPlace? caretPlaceIn(
  PaintedLine line,
  int caret, {
  required double width,
  double? height,
  RenderBox? clip,
}) {
  // What it draws first: a line drawn as something else has no paragraph to ask for.
  final d = line.display;
  final p = d == null ? null : line.paragraph;
  if (p == null) return null;
  final position = TextPosition(offset: d!.toDisplay(caret));
  final o = p.getOffsetForCaret(position, Rect.zero);
  final full = p.getFullHeightForCaret(position), h = height ?? full;
  return (box: p, rect: Rect.fromLTWH(o.dx - width / 2, o.dy - (h - full) / 2, width, h), clip: clip);
}

/// The note's caret as the page draws it.
@immutable
class EditorCaret {
  const EditorCaret({
    required this.line,
    required this.offset,
    required this.width,
    required this.color,
    required this.visible,
    required this.moves,
    this.height,
  });

  /// The line it is on; null while that isn't built.
  final BlockLineState? Function() line;

  /// Where it is in the note.
  final int offset;
  final double width;

  /// The height of the text that would be typed here, where the line is lower (an empty one): the
  /// caret is as high, over and under the line (internal 2061). Null: as high as its line.
  final double? height;
  final Color color;
  final ValueListenable<bool> visible;

  /// How often it was put somewhere: another number, and it glides from where it was drawn. Where
  /// only the page around it moves (a scroll, a picture come in), it goes with its line at once.
  final int moves;

  CaretPlace? get place => line()?.caretPlace(offset, width: width, height: height);
}

/// The note's blocks with the caret over them. It is drawn here, not by its line: an empty line's
/// reaches over the blocks around it, and it glides from one block to another (internal 2061, 2063).
class CaretLayer extends SingleChildRenderObjectWidget {
  const CaretLayer({super.key, required this.caret, required this.glide, required Widget sliver})
    : super(child: sliver);

  /// Null: none is shown.
  final EditorCaret? caret;

  /// From 0, where the caret was, to 1, where it is.
  final Animation<double> glide;

  @override
  RenderCaretLayer createRenderObject(BuildContext context) => RenderCaretLayer(caret, glide);

  @override
  void updateRenderObject(BuildContext context, RenderCaretLayer renderObject) => renderObject
    ..caret = caret
    ..glide = glide;
}

class RenderCaretLayer extends RenderProxySliver {
  RenderCaretLayer(this._caret, this._glide);

  EditorCaret? _caret;
  set caret(EditorCaret? value) {
    if (value == null && _caret == null) return;
    if (attached) _caret?.visible.removeListener(markNeedsPaint);
    _caret = value;
    if (attached) _caret?.visible.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  Animation<double> _glide;
  set glide(Animation<double> value) {
    if (value == _glide) return;
    if (attached) _glide.removeListener(markNeedsPaint);
    _glide = value;
    if (attached) _glide.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _caret?.visible.addListener(markNeedsPaint);
    _glide.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _caret?.visible.removeListener(markNeedsPaint);
    _glide.removeListener(markNeedsPaint);
    super.detach();
  }

  int? _moves;

  /// Where it was drawn last on the page, and how far from its place the glide began (its height as
  /// [_grow]).
  Rect? _drawn;
  Offset _from = Offset.zero;
  double _grow = 0;

  /// Where the caret is drawn now, in this sliver (blinked off too); null: nowhere.
  @visibleForTesting
  Rect? get drawn => _drawn?.translate(0, -ScrollAnchor.startOf(constraints));

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final c = _caret, place = c?.place;
    if (c == null || place == null) {
      _drawn = null; // it comes back where it is then
      _moves = c?.moves;
      return;
    }
    final target = MatrixUtils.transformRect(place.box.getTransformTo(this), place.rect);
    // On the page, not in the note: the lines above it may change height as it moves.
    final start = ScrollAnchor.startOf(constraints), at = target.translate(0, start);
    if (c.moves != _moves) {
      _moves = c.moves;
      final was = _drawn;
      final far = was == null || (was.top - at.top).abs() > constraints.viewportMainAxisExtent;
      _from = far ? Offset.zero : was.topLeft - at.topLeft;
      _grow = far ? 0 : was.height - at.height;
    }
    final left = 1 - Motion.ease.transform(_glide.value);
    final to = target.topLeft + _from * left;
    final now = Rect.fromLTWH(to.dx, to.dy, target.width, target.height + _grow * left);
    _drawn = now.translate(0, start);
    if (!c.visible.value) return;
    final canvas = context.canvas;
    final clip = switch (place.clip) {
      final box? => MatrixUtils.transformRect(box.getTransformTo(this), Offset.zero & box.size),
      null => null,
    };
    // Its text scrolled out at the side of its table: so is the caret.
    final cut = clip != null && (target.left < clip.left || target.right > clip.right);
    if (cut) {
      canvas
        ..save()
        ..clipRect(clip.shift(offset));
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(now.shift(offset), Radius.circular(c.width / 2)),
      Paint()..color = c.color,
    );
    if (cut) canvas.restore();
  }
}
