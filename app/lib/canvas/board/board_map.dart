import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../design/design.dart';
import '../../surface/board_viewport.dart';

/// A small map of the whole board: its cards as grey blocks, its groups as frames, the part in
/// view outlined. A tap goes to that spot; a drag moves the view along.
class BoardMap extends StatelessWidget {
  const BoardMap({
    super.key,
    required this.doc,
    required this.bounds,
    required this.viewport,
    required this.view,
    required this.onSpot,
  });

  final CanvasDoc doc;
  final CanvasRect bounds;
  final BoardViewport viewport;

  /// The board's size on the screen.
  final Size view;
  final void Function(Offset world, {required bool gliding}) onSpot;

  static const size = Size(124, 88);

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors, fit = MapFit(bounds, size);
    return Semantics(
      label: 'Map of the board',
      child: GestureDetector(
        key: const Key('board-map'),
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => onSpot(fit.toWorld(d.localPosition), gliding: true),
        onPanUpdate: (d) => onSpot(fit.toWorld(d.localPosition), gliding: false),
        child: SizedBox.fromSize(
          size: size,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // The blocks are drawn once for a canvas; a pan moves only the outline.
              RepaintBoundary(
                child: CustomPaint(painter: _Blocks(doc, fit, colors.mutedForeground.withValues(alpha: 0.4))),
              ),
              CustomPaint(painter: _View(viewport, view, fit, colors.primary)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Where [bounds] of a canvas lies on a map of [size], [padding] in from its sides.
@immutable
class MapFit {
  MapFit(this.bounds, this.size)
    : scale = math.min(
        (size.width - 2 * padding) / math.max(1, bounds.width),
        (size.height - 2 * padding) / math.max(1, bounds.height),
      );

  static const padding = 8.0;

  final CanvasRect bounds;
  final Size size;
  final double scale;

  Offset get _origin =>
      size.center(Offset.zero) -
      Offset(bounds.left + bounds.width / 2, bounds.top + bounds.height / 2) * scale;

  Offset toMap(Offset world) => world * scale + _origin;
  Offset toWorld(Offset map) => (map - _origin) / scale;
  Rect rect(Rect world) => Rect.fromPoints(toMap(world.topLeft), toMap(world.bottomRight));

  @override
  bool operator ==(Object other) => other is MapFit && other.bounds == bounds && other.size == size;
  @override
  int get hashCode => Object.hash(bounds, size);
}

class _Blocks extends CustomPainter {
  const _Blocks(this.doc, this.fit, this.color);

  final CanvasDoc doc;
  final MapFit fit;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color;
    final frame = Paint()
      ..style = PaintingStyle.stroke
      ..color = color;
    for (final n in doc.nodes) {
      final f = n.frame, r = fit.rect(Rect.fromLTWH(f.left, f.top, f.width, f.height));
      if (n.isGroup) {
        canvas.drawRect(r, frame);
      } else if (n.isCard) {
        // A card too small to see is still a speck.
        canvas.drawRect(
          Rect.fromCenter(
            center: r.center,
            width: math.max(1.5, r.width - 1),
            height: math.max(1.5, r.height - 1),
          ),
          fill,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Blocks old) => !identical(old.doc, doc) || old.fit != fit || old.color != color;
}

class _View extends CustomPainter {
  _View(this.viewport, this.view, this.fit, this.color) : super(repaint: viewport);

  final BoardViewport viewport;
  final Size view;
  final MapFit fit;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Kept on the map, and big enough to see, wherever the board is.
    final room = (Offset.zero & size).deflate(3), r = fit.rect(viewport.visibleWorld(view));
    final left = r.left.clamp(room.left, room.right - 6), top = r.top.clamp(room.top, room.bottom - 6);
    final seen = Rect.fromLTRB(
      left,
      top,
      r.right.clamp(left + 6, room.right),
      r.bottom.clamp(top + 6, room.bottom),
    );
    final outline = RRect.fromRectAndRadius(seen, const Radius.circular(4));
    canvas
      ..drawRRect(outline, Paint()..color = color.withValues(alpha: 0.1))
      ..drawRRect(
        outline,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color,
      );
  }

  @override
  bool shouldRepaint(_View old) =>
      old.viewport != viewport || old.view != view || old.fit != fit || old.color != color;
}
