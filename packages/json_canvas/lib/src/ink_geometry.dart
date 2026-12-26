import 'dart:math' as math;
import 'dart:typed_data';

import 'geometry.dart';
import 'ink.dart';
import 'ink_nibs.dart';

// Stroke geometry: thinning recorded points, the filled outline that is drawn, distances for
// the eraser and for picking. Points are `x, y, pressure` triples (InkStroke.points).

/// The filled shape of a stroke: closed polygons (`x, y` pairs) to fill with the non-zero
/// rule. Every part winds the same way, so overlaps don't cancel.
final class InkOutline {
  const InkOutline(this.polygons);

  final List<Float64List> polygons;

  bool get isEmpty => polygons.isEmpty;

  /// Null for an empty outline.
  CanvasRect? get bounds {
    double? minX, minY, maxX, maxY;
    for (final p in polygons) {
      for (var i = 0; i < p.length; i += 2) {
        minX = minX == null ? p[i] : math.min(minX, p[i]);
        maxX = maxX == null ? p[i] : math.max(maxX, p[i]);
        minY = minY == null ? p[i + 1] : math.min(minY, p[i + 1]);
        maxY = maxY == null ? p[i + 1] : math.max(maxY, p[i + 1]);
      }
    }
    return minX == null ? null : CanvasRect.fromLTRB(minX, minY!, maxX!, maxY!);
  }

  /// Whether [point] is inside (non-zero winding).
  bool contains(CanvasPoint point) {
    var winding = 0;
    for (final p in polygons) {
      final n = p.length ~/ 2;
      for (var i = 0; i < n; i++) {
        final j = (i + 1) % n;
        final ax = p[2 * i], ay = p[2 * i + 1], bx = p[2 * j], by = p[2 * j + 1];
        final side = (bx - ax) * (point.y - ay) - (point.x - ax) * (by - ay);
        if (ay <= point.y) {
          if (by > point.y && side > 0) winding++;
        } else if (by <= point.y && side < 0) {
          winding--;
        }
      }
    }
    return winding != 0;
  }
}

abstract final class InkGeometry {
  /// Drops points that don't change the line by more than [tolerance] (Ramer–Douglas–Peucker).
  static Float64List simplify(Float64List p, double tolerance) {
    final n = p.length ~/ 3;
    if (n <= 2 || tolerance <= 0) return p;
    final keep = List<bool>.filled(n, false);
    keep[0] = true;
    keep[n - 1] = true;
    final stack = <(int, int)>[(0, n - 1)];
    while (stack.isNotEmpty) {
      final (first, last) = stack.removeLast();
      if (last <= first + 1) continue;
      final ax = p[3 * first], ay = p[3 * first + 1], bx = p[3 * last], by = p[3 * last + 1];
      var worst = 0.0, worstIndex = first;
      for (var i = first + 1; i < last; i++) {
        final d = distanceToSegmentXY(p[3 * i], p[3 * i + 1], ax, ay, bx, by);
        if (d > worst) {
          worst = d;
          worstIndex = i;
        }
      }
      if (worst > tolerance) {
        keep[worstIndex] = true;
        stack
          ..add((first, worstIndex))
          ..add((worstIndex, last));
      }
    }
    final out = <double>[];
    for (var i = 0; i < n; i++) {
      if (keep[i]) out.addAll([p[3 * i], p[3 * i + 1], p[3 * i + 2]]);
    }
    return Float64List.fromList(out);
  }

  /// Rounds the corners of the line through the points: each corner becomes a curve that starts
  /// and ends at most [corner] away from it (half a segment on short segments), so long straight
  /// runs stay straight.
  static Float64List smooth(Float64List p, {double corner = 3}) {
    final n = p.length ~/ 3;
    if (n <= 2 || corner <= 0) return p;
    // The point on a→b at most `corner` from a.
    (double, double, double) along(int a, int b) {
      final dx = p[3 * b] - p[3 * a], dy = p[3 * b + 1] - p[3 * a + 1];
      final length = math.sqrt(dx * dx + dy * dy);
      final t = length > 0 ? math.min(0.5, corner / length) : 0.5;
      return (p[3 * a] + dx * t, p[3 * a + 1] + dy * t, p[3 * a + 2] + (p[3 * b + 2] - p[3 * a + 2]) * t);
    }

    final out = <double>[p[0], p[1], p[2]];
    for (var i = 1; i < n - 1; i++) {
      final vx = p[3 * i], vy = p[3 * i + 1], vp = p[3 * i + 2];
      final (sx, sy, sp) = along(i, i - 1);
      final (ex, ey, ep) = along(i, i + 1);
      final steps = (math.sqrt((ex - sx) * (ex - sx) + (ey - sy) * (ey - sy)) / 1.5).truncate().clamp(2, 8);
      for (var step = 0; step <= steps; step++) {
        final t = step / steps, u = 1 - t;
        out
          ..add(u * u * sx + 2 * u * t * vx + t * t * ex)
          ..add(u * u * sy + 2 * u * t * vy + t * t * ey)
          ..add(u * u * sp + 2 * u * t * vp + t * t * ep);
      }
    }
    out.addAll([p[3 * (n - 1)], p[3 * (n - 1) + 1], p[3 * (n - 1) + 2]]);
    return Float64List.fromList(out);
  }

  /// Half the drawn width at a point, for the round tips (the flat nibs: `InkNib`).
  static double radius(InkTool tool, double width, double pressure) {
    final p = pressure.clamp(0.0, 1.0);
    return switch (tool) {
      InkTool.pen => math.max(0.3, width / 2 * (0.4 + 1.2 * p)),
      InkTool.brush => math.max(0.2, width / 2 * (0.1 + 1.4 * math.pow(p, 1.3))),
      InkTool.pencil => math.max(0.3, width / 2 * (0.7 + 0.6 * p)),
      InkTool.marker || InkTool.fineliner || InkTool.fountain => math.max(0.3, width / 2),
    };
  }

  /// The filled shape of a stroke: both sides, round caps, and a disc on sharp turns; the
  /// highlighter and the fountain pen sweep a flat nib (`InkNib`).
  static InkOutline outline(InkStroke stroke) =>
      outlineOf(stroke.tool, stroke.width, stroke.points);

  static InkOutline outlineOf(InkTool tool, double width, Float64List raw) {
    if (InkNib.of(tool, width) case final nib?) return nib.sweep(_dedupe(smooth(raw)));
    final p = _dedupe(smooth(raw, corner: math.max(2, width)));
    final n = p.length ~/ 3;
    if (n == 0) return const InkOutline([]);
    if (n == 1) return InkOutline([_polygon(_arc(p[0], p[1], radius(tool, width, p[2]), 0, -2 * math.pi))]);
    final taper = tool == InkTool.brush ? _taper(p, width) : null;
    double r(int i) => radius(tool, width, p[3 * i + 2]) * (taper?[i] ?? 1);
    final left = <double>[], right = <double>[];
    final angles = Float64List(n);
    for (var i = 0; i < n; i++) {
      final b = math.max(0, i - 1), a = math.min(n - 1, i + 1);
      final angle = math.atan2(p[3 * a + 1] - p[3 * b + 1], p[3 * a] - p[3 * b]);
      final half = r(i);
      final nx = -math.sin(angle) * half, ny = math.cos(angle) * half;
      left.addAll([p[3 * i] + nx, p[3 * i + 1] + ny]);
      right.addAll([p[3 * i] - nx, p[3 * i + 1] - ny]);
      angles[i] = angle;
    }
    final last = n - 1;
    final shape = <double>[
      ...left,
      ..._arc(p[3 * last], p[3 * last + 1], r(last), angles[last] + math.pi / 2, -math.pi),
      for (var i = n - 2; i >= 0; i--) ...[right[2 * i], right[2 * i + 1]],
      ..._arc(p[0], p[1], r(0), angles[0] - math.pi / 2, -math.pi),
    ];
    final polygons = [_polygon(shape)];
    // Sharp turns open a gap on the outside of the bend: a disc closes it.
    for (var i = 1; i < n - 1; i++) {
      final a = math.atan2(p[3 * i + 1] - p[3 * i - 2], p[3 * i] - p[3 * i - 3]);
      final b = math.atan2(p[3 * i + 4] - p[3 * i + 1], p[3 * i + 3] - p[3 * i]);
      var turn = (a - b).abs();
      if (turn > math.pi) turn = 2 * math.pi - turn;
      if (turn > 0.5) {
        polygons.add(_polygon(_arc(p[3 * i], p[3 * i + 1], r(i), 0, -2 * math.pi)));
      }
    }
    return InkOutline(polygons);
  }

  /// Distance from a point to the stroke's center line.
  static double distanceToStroke(CanvasPoint point, InkStroke stroke) {
    final p = stroke.points;
    if (p.isEmpty) return double.infinity;
    if (p.length == 3) return point.distanceTo(CanvasPoint(p[0], p[1]));
    var best = double.infinity;
    for (var i = 0; i + 5 < p.length; i += 3) {
      best = math.min(best, distanceToSegmentXY(point.x, point.y, p[i], p[i + 1], p[i + 3], p[i + 4]));
    }
    return best;
  }

  /// The brush's ends: the width grows over the first and last three widths of the stroke
  /// (a third of a short one each), from a fifth.
  static Float64List _taper(Float64List p, double width) {
    final n = p.length ~/ 3;
    final along = Float64List(n);
    for (var i = 1; i < n; i++) {
      final dx = p[3 * i] - p[3 * i - 3], dy = p[3 * i + 1] - p[3 * i - 2];
      along[i] = along[i - 1] + math.sqrt(dx * dx + dy * dy);
    }
    final total = along[n - 1], reach = math.min(3 * width, total / 3);
    final out = Float64List(n);
    for (var i = 0; i < n; i++) {
      final t = reach <= 0 ? 1.0 : math.min(1.0, math.min(along[i], total - along[i]) / reach);
      out[i] = 0.2 + 0.8 * t;
    }
    return out;
  }

  static Float64List _dedupe(Float64List p) {
    final out = <double>[];
    for (var i = 0; i < p.length; i += 3) {
      if (out.isNotEmpty) {
        final dx = p[i] - out[out.length - 3], dy = p[i + 1] - out[out.length - 2];
        if (math.sqrt(dx * dx + dy * dy) < 0.05) continue;
      }
      out.addAll([p[i], p[i + 1], p[i + 2]]);
    }
    return Float64List.fromList(out);
  }

  /// An arc as short lines (`x, y` pairs), always turning the same way.
  static List<double> _arc(double cx, double cy, double r, double start, double sweep) {
    final steps = math.max(4, (sweep.abs() / (math.pi / 8)).truncate());
    return [
      for (var step = 0; step <= steps; step++) ...[
        cx + math.cos(start + sweep * step / steps) * r,
        cy + math.sin(start + sweep * step / steps) * r,
      ],
    ];
  }

  static Float64List _polygon(List<double> xy) => Float64List.fromList(xy);
}
