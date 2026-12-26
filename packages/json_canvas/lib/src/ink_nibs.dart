import 'dart:math' as math;
import 'dart:typed_data';

import 'ink.dart';
import 'ink_geometry.dart';

// Flat nibs (CANVAS.md §2 "Pen types"): the highlighter's chisel tip and the fountain pen's
// nib. A flat nib held at a fixed angle and swept along the stroke leaves, between each two
// points, the convex hull of the nib at both: their union is the stroke. Its width follows
// the direction (broad across the nib, a hairline along it) and its ends are square.

/// A flat nib: a thin rectangle [length] long and [thickness] thick, its long side at [angle]
/// (radians, y down).
final class InkNib {
  const InkNib({required this.length, required this.thickness, required this.angle, this.pressure = 0});

  final double length, thickness, angle;

  /// How much the pressure lengthens the nib: its length is `length × (1 − pressure / 2 +
  /// pressure × p)` at pressure p, so p = ½ gives [length].
  final double pressure;

  /// The highlighter's chisel standing upright (a quarter as thick as tall) and the fountain
  /// pen's nib from bottom left to top right (an eighth as thick); null for round tips.
  static InkNib? of(InkTool tool, double width) => switch (tool) {
    InkTool.marker => InkNib(length: width, thickness: math.max(1, width / 4), angle: math.pi / 2),
    InkTool.fountain => InkNib(
      length: width,
      thickness: math.max(0.35, width / 8),
      angle: -math.pi / 4,
      pressure: 0.6,
    ),
    _ => null,
  };

  double _half(double p) => length * (1 - pressure / 2 + pressure * p.clamp(0.0, 1.0)) / 2;

  /// The nib's corners at (x, y) and pressure [p], into [out] (`x, y` pairs).
  void _corners(double x, double y, double p, List<double> out) {
    final h = _half(p), t = thickness / 2;
    final ux = math.cos(angle), uy = math.sin(angle);
    out.addAll([
      x - ux * h - uy * t, y - uy * h + ux * t, //
      x + ux * h - uy * t, y + uy * h + ux * t,
      x + ux * h + uy * t, y + uy * h - ux * t,
      x - ux * h + uy * t, y - uy * h - ux * t,
    ]);
  }

  /// The swept shape of [points] (`x, y, pressure` triples, already smoothed).
  InkOutline sweep(Float64List points) {
    final n = points.length ~/ 3;
    if (n == 0) return const InkOutline([]);
    final polygons = <Float64List>[];
    if (n == 1) {
      final corners = <double>[];
      _corners(points[0], points[1], points[2], corners);
      return InkOutline([_hull(corners)]);
    }
    for (var i = 0; i + 1 < n; i++) {
      final corners = <double>[];
      _corners(points[3 * i], points[3 * i + 1], points[3 * i + 2], corners);
      _corners(points[3 * i + 3], points[3 * i + 4], points[3 * i + 5], corners);
      polygons.add(_hull(corners));
    }
    return InkOutline(polygons);
  }

  /// The convex hull of `x, y` pairs (Andrew's monotone chain), every one wound the same way
  /// (as the round tips' arcs), so the parts add up under the non-zero rule.
  static Float64List _hull(List<double> xy) {
    final pts = [for (var i = 0; i < xy.length; i += 2) (xy[i], xy[i + 1])]
      ..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
    double cross((double, double) o, (double, double) a, (double, double) b) =>
        (a.$1 - o.$1) * (b.$2 - o.$2) - (a.$2 - o.$2) * (b.$1 - o.$1);
    final lower = <(double, double)>[], upper = <(double, double)>[];
    for (final p in pts) {
      while (lower.length >= 2 && cross(lower[lower.length - 2], lower.last, p) <= 0) {
        lower.removeLast();
      }
      lower.add(p);
    }
    for (final p in pts.reversed) {
      while (upper.length >= 2 && cross(upper[upper.length - 2], upper.last, p) <= 0) {
        upper.removeLast();
      }
      upper.add(p);
    }
    final hull = [...lower.sublist(0, lower.length - 1), ...upper.sublist(0, upper.length - 1)];
    // The chain's shoelace area is positive; the arcs' (a negative sweep) is negative.
    return Float64List.fromList([
      for (final (x, y) in hull.reversed) ...[x, y],
    ]);
  }
}
