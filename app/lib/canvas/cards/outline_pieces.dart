import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// A rounded rectangle's outline as eight paths (four sides, four corners) instead of one
/// shape, so nothing is drawn over its middle. On macOS a native view (a live web card's page)
/// takes the pointer wherever Flutter draws nothing over it, and Flutter's engine counts each
/// drawing's whole bounds as drawn: one rounded rectangle around the page would cover all of
/// it and send its scrolls and clicks to the board; its pieces cover only its edges (a web page on the board couldn't be scrolled, internal 1159).
List<Path> outlinePieces(RRect r) {
  final (l, t, rt, b) = (r.left, r.top, r.right, r.bottom);
  Path line(double x1, double y1, double x2, double y2) => Path()
    ..moveTo(x1, y1)
    ..lineTo(x2, y2);
  Path? corner(double left, double top, double rx, double ry, double start) => rx <= 0 || ry <= 0
      ? null
      : (Path()..addArc(Rect.fromLTWH(left, top, rx * 2, ry * 2), start, math.pi / 2));
  return [
    line(l + r.tlRadiusX, t, rt - r.trRadiusX, t),
    line(rt, t + r.trRadiusY, rt, b - r.brRadiusY),
    line(rt - r.brRadiusX, b, l + r.blRadiusX, b),
    line(l, b - r.blRadiusY, l, t + r.tlRadiusY),
    ?corner(l, t, r.tlRadiusX, r.tlRadiusY, math.pi),
    ?corner(rt - r.trRadiusX * 2, t, r.trRadiusX, r.trRadiusY, -math.pi / 2),
    ?corner(rt - r.brRadiusX * 2, b - r.brRadiusY * 2, r.brRadiusX, r.brRadiusY, 0),
    ?corner(l, b - r.blRadiusY * 2, r.blRadiusX, r.blRadiusY, math.pi / 2),
  ];
}

/// Strokes [r]'s outline with [paint] (a stroke) in pieces ([outlinePieces]).
void drawOutlinePieces(Canvas canvas, RRect r, Paint paint) {
  for (final piece in outlinePieces(r)) {
    canvas.drawPath(piece, paint);
  }
}

/// A card's outline inside its bounds, [width] wide, in pieces ([outlinePieces]): drawn in
/// front of a live web card's page, which then keeps its own pointer on macOS.
class OutlinePainter extends CustomPainter {
  const OutlinePainter({required this.color, required this.width, required this.radius});

  final Color color;
  final double width;
  final BorderRadius radius;

  @override
  void paint(Canvas canvas, Size size) {
    // As a border inside the bounds draws: the stroke's middle half its width in.
    final rect = radius.toRRect(Offset.zero & size).deflate(width / 2);
    drawOutlinePieces(
      canvas,
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(OutlinePainter old) => old.color != color || old.width != width || old.radius != radius;
}
