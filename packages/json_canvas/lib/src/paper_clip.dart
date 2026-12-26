import 'dart:math' as math;
import 'dart:typed_data';

import 'geometry.dart';
import 'paper.dart';

/// Ink on a paper canvas stays on the paper (CANVAS.md §4 "Paper"): what is drawn off a page
/// is cut at its edge, as a pen leaving a sheet.
extension PaperClip on CanvasPaper {
  /// Whether ([x], [y]) is on a page (not in a gap between two, not beside the stack).
  bool onPage(double x, double y) => page(pageAt(y)).contains(CanvasPoint(x, y));

  /// The parts of a stroke's `x, y, pressure` [points] that are on the pages, in order: one
  /// part per stretch on a page, cut where it crosses a page's edge (the point there
  /// interpolated, its pressure too). A stroke all on the pages comes back as it is; one all
  /// off them, as nothing.
  List<Float64List> clip(Float64List points) {
    final n = points.length ~/ 3;
    if (n == 0) return const [];
    var inside = true;
    for (var i = 0; i < n && inside; i++) {
      inside = onPage(points[3 * i], points[3 * i + 1]);
    }
    if (inside && (n == 1 || _onePage(points))) return [points];
    if (n == 1) return const [];
    final parts = <Float64List>[];
    var part = <double>[];
    var open = false; // the last segment ended on a page, at its end
    void close() {
      if (part.length >= 6) parts.add(Float64List.fromList(part));
      part = <double>[];
      open = false;
    }

    for (var i = 0; i + 1 < n; i++) {
      final a = 3 * i, b = a + 3;
      final spans = _spans(points[a], points[a + 1], points[b], points[b + 1]);
      if (spans.isEmpty) close();
      for (final (t0, t1) in spans) {
        if (!(open && t0 == 0)) {
          close();
          part.addAll(_at(points, a, t0));
        }
        part.addAll(_at(points, a, t1));
        open = t1 == 1;
        if (!open) close();
      }
    }
    close();
    return parts;
  }

  /// Every point on the same page: a stroke crossing a gap from one page to the next is cut.
  bool _onePage(Float64List points) {
    final first = pageAt(points[1]);
    for (var i = 4; i < points.length; i += 3) {
      if (pageAt(points[i]) != first) return false;
    }
    return true;
  }

  /// Where the segment from (ax, ay) to (bx, by) is on a page: (t0, t1) along it, in order.
  List<(double, double)> _spans(double ax, double ay, double bx, double by) {
    final from = pageAt(math.min(ay, by)), to = pageAt(math.max(ay, by));
    final spans = <(double, double)>[];
    for (var p = from; p <= to; p++) {
      if (_cut(page(p), ax, ay, bx, by) case final span?) spans.add(span);
    }
    spans.sort((x, y) => x.$1.compareTo(y.$1));
    return spans;
  }

  /// Liang–Barsky: the part of the segment inside [r], or null.
  static (double, double)? _cut(CanvasRect r, double ax, double ay, double bx, double by) {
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
    // Touching a corner or an edge only: not on the page.
    if (t0 >= t1 && (dx != 0 || dy != 0)) return null;
    return (t0, t1);
  }

  static List<double> _at(Float64List points, int a, double t) => [
    for (var k = 0; k < 3; k++) points[a + k] + (points[a + 3 + k] - points[a + k]) * t,
  ];
}
