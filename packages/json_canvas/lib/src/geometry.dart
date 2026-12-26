import 'dart:math' as math;

/// A point, or a vector, in canvas coordinates.
final class CanvasPoint {
  const CanvasPoint(this.x, this.y);

  static const zero = CanvasPoint(0, 0);

  final double x, y;

  double distanceTo(CanvasPoint other) => _hypot(other.x - x, other.y - y);

  CanvasPoint operator +(CanvasPoint other) => CanvasPoint(x + other.x, y + other.y);
  CanvasPoint operator -(CanvasPoint other) => CanvasPoint(x - other.x, y - other.y);
  CanvasPoint operator *(double factor) => CanvasPoint(x * factor, y * factor);

  @override
  bool operator ==(Object other) => other is CanvasPoint && other.x == x && other.y == y;
  @override
  int get hashCode => Object.hash(x, y);
  @override
  String toString() => '($x, $y)';
}

final class CanvasSize {
  const CanvasSize(this.width, this.height);

  final double width, height;

  @override
  bool operator ==(Object other) => other is CanvasSize && other.width == width && other.height == height;
  @override
  int get hashCode => Object.hash(width, height);
  @override
  String toString() => '$width×$height';
}

/// An axis-aligned box. Containment of a point is half-open (the right and bottom edges are
/// outside) and boxes that only touch don't intersect, as with CoreGraphics' `CGRect`. A box
/// with a negative width or height (an inset bigger than the box) contains and touches nothing.
final class CanvasRect {
  const CanvasRect(this.left, this.top, this.width, this.height);

  const CanvasRect.fromLTRB(this.left, this.top, double right, double bottom)
      : width = right - left,
        height = bottom - top;

  static const zero = CanvasRect(0, 0, 0, 0);

  final double left, top, width, height;

  double get right => left + width;
  double get bottom => top + height;
  double get centerX => left + width / 2;
  double get centerY => top + height / 2;
  CanvasPoint get origin => CanvasPoint(left, top);
  CanvasPoint get center => CanvasPoint(centerX, centerY);
  CanvasSize get size => CanvasSize(width, height);
  double get area => width * height;

  bool get _isNull => width < 0 || height < 0;

  bool contains(CanvasPoint p) => p.x >= left && p.x < right && p.y >= top && p.y < bottom;

  /// Whether [other] lies inside, edges included.
  bool containsRect(CanvasRect other) =>
      !_isNull &&
      !other._isNull &&
      other.left >= left &&
      other.right <= right &&
      other.top >= top &&
      other.bottom <= bottom;

  bool intersects(CanvasRect other) =>
      !_isNull &&
      !other._isNull &&
      left < other.right &&
      other.left < right &&
      top < other.bottom &&
      other.top < bottom;

  CanvasRect union(CanvasRect other) => CanvasRect.fromLTRB(
        math.min(left, other.left),
        math.min(top, other.top),
        math.max(right, other.right),
        math.max(bottom, other.bottom),
      );

  /// Moves every edge inwards by [dx] and [dy] (negative values grow the box).
  CanvasRect inset(double dx, double dy) => CanvasRect(left + dx, top + dy, width - 2 * dx, height - 2 * dy);

  CanvasRect translate(double dx, double dy) => CanvasRect(left + dx, top + dy, width, height);

  CanvasRect moveTo(double x, double y) => CanvasRect(x, y, width, height);

  /// The smallest box with whole-number edges that holds this one.
  CanvasRect get integral =>
      CanvasRect.fromLTRB(left.floorToDouble(), top.floorToDouble(), right.ceilToDouble(), bottom.ceilToDouble());

  @override
  bool operator ==(Object other) =>
      other is CanvasRect &&
      other.left == left &&
      other.top == top &&
      other.width == width &&
      other.height == height;
  @override
  int get hashCode => Object.hash(left, top, width, height);
  @override
  String toString() => 'CanvasRect($left, $top, $width, $height)';
}

/// The union of [rects], or null when there are none.
CanvasRect? unionOf(Iterable<CanvasRect> rects) {
  CanvasRect? out;
  for (final rect in rects) {
    out = out?.union(rect) ?? rect;
  }
  return out;
}

double _hypot(double dx, double dy) => math.sqrt(dx * dx + dy * dy);

/// Distance from [p] to the segment [a]–[b].
double distanceToSegment(CanvasPoint p, CanvasPoint a, CanvasPoint b) =>
    distanceToSegmentXY(p.x, p.y, a.x, a.y, b.x, b.y);

double distanceToSegmentXY(double px, double py, double ax, double ay, double bx, double by) {
  final dx = bx - ax, dy = by - ay;
  final lengthSquared = dx * dx + dy * dy;
  if (lengthSquared <= 0) return _hypot(px - ax, py - ay);
  final t = (((px - ax) * dx + (py - ay) * dy) / lengthSquared).clamp(0.0, 1.0);
  return _hypot(px - (ax + t * dx), py - (ay + t * dy));
}
