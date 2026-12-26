import 'dart:math' as math;
import 'dart:typed_data';

import 'geometry.dart';

// Shapes and straight lines drawn with ink (CANVAS.md §2 "Shapes", §4): each is one stroke,
// points along it at an even pressure, so it is picked, moved, erased and merged as a stroke.

/// The Shapes tool's kinds, in its panel's order.
enum InkShape { line, arrow, rectangle, ellipse, triangle }

/// The pressure a shape's points get: a pen's width at ½ is its set width.
const double shapePressure = 0.5;

/// The points of [shape] dragged from [from] to [to] (canvas points): a line or an arrow from
/// one to the other, the others in the box between them (the triangle's point at the top
/// middle). An arrow runs from its tail to its point, then along one barb and back to draw the
/// other; its head grows with [width] and the length. Closed shapes end where they start.
Float64List shapePoints(InkShape shape, CanvasPoint from, CanvasPoint to, {double width = 3}) {
  final left = math.min(from.x, to.x), right = math.max(from.x, to.x);
  final top = math.min(from.y, to.y), bottom = math.max(from.y, to.y);
  final xy = switch (shape) {
    InkShape.line => [from.x, from.y, to.x, to.y],
    InkShape.arrow => _arrow(from, to, width),
    InkShape.rectangle => [left, top, right, top, right, bottom, left, bottom, left, top],
    InkShape.ellipse => _ellipse(left, top, right, bottom),
    InkShape.triangle => [(left + right) / 2, top, right, bottom, left, bottom, (left + right) / 2, top],
  };
  final out = Float64List(xy.length ~/ 2 * 3);
  for (var i = 0, j = 0; i < xy.length; i += 2, j += 3) {
    out
      ..[j] = xy[i]
      ..[j + 1] = xy[i + 1]
      ..[j + 2] = shapePressure;
  }
  return out;
}

List<double> _arrow(CanvasPoint from, CanvasPoint to, double width) {
  final dx = to.x - from.x, dy = to.y - from.y;
  final length = math.sqrt(dx * dx + dy * dy);
  if (length < 1e-6) return [from.x, from.y, to.x, to.y];
  final head = math.min(length * 0.4, 10 + 3 * width);
  final angle = math.atan2(dy, dx);
  const spread = 0.48; // about 27° each side
  double bx(double a) => to.x - math.cos(a) * head;
  double by(double a) => to.y - math.sin(a) * head;
  return [
    from.x, from.y, to.x, to.y, //
    bx(angle - spread), by(angle - spread),
    to.x, to.y,
    bx(angle + spread), by(angle + spread),
  ];
}

List<double> _ellipse(double left, double top, double right, double bottom) {
  final cx = (left + right) / 2, cy = (top + bottom) / 2, rx = (right - left) / 2, ry = (bottom - top) / 2;
  // About one point per 4 points of the rim, 24 at least.
  final around = math.pi * (3 * (rx + ry) - math.sqrt((3 * rx + ry) * (rx + 3 * ry)));
  final steps = (around / 4).ceil().clamp(24, 360);
  return [
    for (var i = 0; i <= steps; i++) ...[
      cx + rx * math.cos(-math.pi / 2 + 2 * math.pi * i / steps),
      cy + ry * math.sin(-math.pi / 2 + 2 * math.pi * i / steps),
    ],
  ];
}

/// A held stroke made straight (CANVAS.md §2 "Hold to straighten"): from its first point to
/// [end] (its last when null), at the stroke's mean pressure.
Float64List straightened(Float64List points, {CanvasPoint? end}) {
  final n = points.length ~/ 3;
  if (n == 0) return points;
  var sum = 0.0;
  for (var i = 2; i < points.length; i += 3) {
    sum += points[i];
  }
  final pressure = sum / n;
  return Float64List.fromList([
    points[0],
    points[1],
    pressure,
    end?.x ?? points[3 * (n - 1)],
    end?.y ?? points[3 * (n - 1) + 1],
    pressure,
  ]);
}
