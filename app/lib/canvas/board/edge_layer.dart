import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../ink/canvas_palette.dart';

/// The arrows, in canvas points (drawn under the board's transform): a curve from side to
/// side (`EdgeRoute`, sides left out pick the nearest), arrowheads at the ends that have one,
/// the label on a patch of board color at the middle.
class EdgeLayer extends CustomPainter {
  EdgeLayer({
    required this.doc,
    required this.palette,
    required this.labelStyle,
    required this.textDirection,
    this.labels = true,
  });

  final CanvasDoc doc;
  final CanvasPalette palette;
  final TextStyle labelStyle;
  final TextDirection textDirection;

  /// Whether the arrows' labels show (from far they are too small to read).
  final bool labels;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = CanvasPalette.edgeWidth
      ..strokeCap = StrokeCap.round;
    final fill = Paint();
    for (final edge in doc.edges) {
      final route = doc.routeFor(edge);
      if (route == null) continue;
      final color = palette.color(edge.color) ?? palette.line;
      stroke.color = color;
      fill.color = color;
      canvas.drawPath(
        Path()
          ..moveTo(route.start.x, route.start.y)
          ..cubicTo(
            route.control1.x,
            route.control1.y,
            route.control2.x,
            route.control2.y,
            route.end.x,
            route.end.y,
          ),
        stroke,
      );
      if (edge.fromEnd == CanvasEdgeEnd.arrow) canvas.drawPath(_head(route.arrowHead(atStart: true)), fill);
      if (edge.toEnd == CanvasEdgeEnd.arrow) canvas.drawPath(_head(route.arrowHead(atStart: false)), fill);
      final label = edge.label;
      if (labels && label != null && label.isNotEmpty) _label(canvas, label, route.middle);
    }
  }

  static Path _head(List<CanvasPoint> p) => Path()
    ..moveTo(p[0].x, p[0].y)
    ..lineTo(p[1].x, p[1].y)
    ..lineTo(p[2].x, p[2].y)
    ..close();

  /// An arrow's [label] laid out as it is drawn (in canvas points).
  static TextPainter labelText(String label, TextStyle style, TextDirection textDirection) => TextPainter(
    text: TextSpan(text: label, style: style),
    textDirection: textDirection,
    maxLines: 3,
    ellipsis: '…',
  )..layout(maxWidth: 240);

  /// The patch an arrow's label is drawn on, around [text] centered at [at].
  static Rect labelBox(TextPainter text, CanvasPoint at) =>
      Rect.fromCenter(center: Offset(at.x, at.y), width: text.width + 12, height: text.height + 6);

  void _label(Canvas canvas, String label, CanvasPoint at) {
    final text = labelText(label, labelStyle, textDirection);
    final box = labelBox(text, at);
    canvas.drawRRect(RRect.fromRectAndRadius(box, palette.corner(4)), Paint()..color = palette.board);
    text.paint(canvas, box.topLeft + const Offset(6, 3));
    text.dispose();
  }

  @override
  bool shouldRepaint(EdgeLayer old) =>
      !identical(old.doc, doc) ||
      old.palette != palette ||
      old.labelStyle != labelStyle ||
      old.labels != labels;
}
