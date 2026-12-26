import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/widgets.dart' show EdgeInsets;
import 'package:json_canvas/json_canvas.dart' show CanvasRect;

import '../surface/board_viewport.dart';
import '../surface/paper_limits.dart';

/// A PDF's pages one under the other as the view shows them, in points: each centred on the
/// widest, `gap` apart, the first at the top.
final class PdfLayout {
  factory PdfLayout(Float64List sizes, {double gap = 12}) {
    final count = sizes.length ~/ 2;
    var widest = 0.0;
    for (var i = 0; i < count; i++) {
      widest = math.max(widest, sizes[2 * i]);
    }
    final pages = <Rect>[];
    var top = 0.0;
    for (var i = 0; i < count; i++) {
      final w = sizes[2 * i], h = sizes[2 * i + 1];
      pages.add(Rect.fromLTWH((widest - w) / 2, top, w, h));
      top += h + gap;
    }
    return PdfLayout._(pages, widest, count == 0 ? 0 : top - gap);
  }

  PdfLayout._(this.pages, this.width, this.height);

  final List<Rect> pages;
  final double width, height;

  int get count => pages.length;
  Rect get bounds => Rect.fromLTWH(0, 0, width, height);

  /// The page at [y], or the nearest (a gap is the page above's).
  int pageAt(double y) {
    var low = 0, high = pages.length - 1;
    if (high < 0) return 0;
    while (low < high) {
      final mid = (low + high + 1) >> 1;
      if (pages[mid].top <= y) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return low;
  }

  /// The pages [area] touches, first to last; empty when it touches none.
  Iterable<int> pagesIn(Rect area) sync* {
    if (pages.isEmpty) return;
    for (var i = pageAt(area.top); i < pages.length && pages[i].top <= area.bottom; i++) {
      if (pages[i].overlaps(area)) yield i;
    }
  }

  /// The pages in [area], as one path (where the stroke being drawn shows).
  Path pagesPath(Rect area) {
    final path = Path();
    for (final i in pagesIn(area)) {
      path.addRect(pages[i]);
    }
    return path;
  }

  /// A stroke's `x, y, pressure` [points] (view points) cut at the pages' edges: each part on
  /// a page, in that page's points (from its top-left corner). A part per stretch on a page,
  /// the point where it crosses an edge interpolated.
  List<(int, Float64List)> cut(Float64List points) {
    final n = points.length ~/ 3;
    if (n == 0) return const [];
    var minX = double.infinity, minY = double.infinity, maxX = -double.infinity, maxY = -double.infinity;
    for (var i = 0; i < n; i++) {
      minX = math.min(minX, points[3 * i]);
      maxX = math.max(maxX, points[3 * i]);
      minY = math.min(minY, points[3 * i + 1]);
      maxY = math.max(maxY, points[3 * i + 1]);
    }
    final parts = <(int, Float64List)>[];
    for (final page in pagesIn(Rect.fromLTRB(minX, minY, maxX, maxY))) {
      final rect = pages[page];
      for (final part in clipToRect(points, rect)) {
        for (var i = 0; i < part.length; i += 3) {
          part[i] -= rect.left;
          part[i + 1] -= rect.top;
        }
        parts.add((page, part));
      }
    }
    return parts;
  }
}

/// The stretches of a polyline's `x, y, pressure` [points] inside [r], in order, cut where it
/// crosses the edge (Liang–Barsky on each segment). A dot inside is kept.
List<Float64List> clipToRect(Float64List points, Rect r) {
  final n = points.length ~/ 3;
  if (n == 1) return r.contains(Offset(points[0], points[1])) ? [Float64List.fromList(points)] : const [];
  final parts = <Float64List>[];
  var part = <double>[];
  var open = false;
  void close() {
    if (part.length >= 6) parts.add(Float64List.fromList(part));
    part = <double>[];
    open = false;
  }

  List<double> at(int a, double t) => [
    for (var k = 0; k < 3; k++) points[a + k] + (points[a + 3 + k] - points[a + k]) * t,
  ];

  for (var i = 0; i + 1 < n; i++) {
    final a = 3 * i;
    final span = _cut(r, points[a], points[a + 1], points[a + 3], points[a + 4]);
    if (span == null) {
      close();
      continue;
    }
    final (t0, t1) = span;
    if (!(open && t0 == 0)) {
      close();
      part.addAll(at(a, t0));
    }
    part.addAll(at(a, t1));
    open = t1 == 1;
    if (!open) close();
  }
  close();
  return parts;
}

(double, double)? _cut(Rect r, double ax, double ay, double bx, double by) {
  final dx = bx - ax, dy = by - ay;
  var t0 = 0.0, t1 = 1.0;
  for (final (p, q) in [(-dx, ax - r.left), (dx, r.right - ax), (-dy, ay - r.top), (dy, r.bottom - ay)]) {
    if (p == 0) {
      if (q < 0) return null;
      continue;
    }
    final t = q / p;
    if (p < 0) {
      if (t > t1) return null;
      t0 = math.max(t0, t);
    } else {
      if (t < t0) return null;
      t1 = math.min(t1, t);
    }
  }
  if (t0 >= t1 && (dx != 0 || dy != 0)) return null;
  return (t0, t1);
}

/// A PDF view's limits for [BoardViewport.limits]: the pages stay in view as a paper
/// canvas's do (centred across while they fit, zoomed out to 10 %), a pan let go glides on.
final class PdfLimits implements ViewLimits {
  PdfLimits(this._now);

  final ({PdfLayout layout, Size size, EdgeInsets room})? Function() _now;

  @override
  double get minScale => switch (_now()) {
    final now? when now.layout.width > 0 => paperMinScale(now.layout.width, now.size),
    _ => BoardViewport.minScale,
  };

  @override
  Offset clamp(double scale, Offset offset) => switch (_now()) {
    final now? when !now.size.isEmpty && now.layout.count > 0 => paperClamp(
      CanvasRect(0, 0, now.layout.width, now.layout.height),
      scale,
      offset,
      now.size,
      now.room,
    ),
    _ => offset,
  };
}
