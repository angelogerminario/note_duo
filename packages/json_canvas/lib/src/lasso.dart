import 'dart:math' as math;
import 'dart:typed_data';

import 'geometry.dart';
import 'model.dart';
import 'paper.dart';
import 'stroke_editing.dart';

// The lasso (CANVAS.md §3 "Lasso"): a path drawn around things selects what is mostly inside
// it; on a paper canvas, a selection (the lasso's or the selection rectangle's) takes only what
// is on the page where it started.

/// Even–odd: whether ([x], [y]) is inside the closed [polygon].
bool polygonContains(List<CanvasPoint> polygon, double x, double y) {
  var inside = false;
  for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    final a = polygon[i], b = polygon[j];
    if ((a.y > y) != (b.y > y) && x < (b.x - a.x) * (y - a.y) / (b.y - a.y) + a.x) inside = !inside;
  }
  return inside;
}

/// Whether most of a stroke's `x, y, pressure` [points], shifted by ([dx], [dy]), are inside
/// [polygon]: 6 in 10, at most about 40 of them sampled along a long stroke.
bool mostlyInside(Float64List points, List<CanvasPoint> polygon, {double dx = 0, double dy = 0}) {
  final n = points.length ~/ 3, step = math.max(1, n ~/ 40);
  var inside = 0, seen = 0;
  for (var i = 0; i < n; i += step) {
    seen++;
    if (polygonContains(polygon, points[3 * i] + dx, points[3 * i + 1] + dy)) inside++;
  }
  return seen > 0 && inside >= 0.6 * seen;
}

extension PaperPageOf on CanvasPaper {
  /// The page nearest height [y]: in the gap between two, the nearer one.
  int nearestPage(double y) {
    final i = pageAt(y), bottom = page(i).bottom;
    return i + 1 < count && y - bottom > CanvasPaper.gap / 2 ? i + 1 : i;
  }

  /// The page [rect] is on: the one its middle is on (a gap counts with the page above).
  int pageOf(CanvasRect rect) => pageAt(rect.centerY);
}

extension LassoPick on CanvasDoc {
  /// What a lasso around [polygon] picks: the cards and groups mostly inside it (6 of the 9
  /// points of a 3 × 3 grid over their frame), the strokes mostly inside it ([mostlyInside]),
  /// a drawing whose every stroke is as its node.
  StrokePick pickInside(List<CanvasPoint> polygon) {
    final nodes = <String>{}, strokes = <StrokeRef>{};
    if (polygon.length < 3) return (nodes: nodes, strokes: strokes);
    final area = _bounds(polygon);
    for (final node in this.nodes) {
      final frame = node.frame;
      if (!frame.intersects(area)) continue;
      final ink = node.ink;
      if (ink == null) {
        var inside = 0;
        for (var i = 0; i < 9; i++) {
          final x = frame.left + frame.width * (i % 3) / 2, y = frame.top + frame.height * (i ~/ 3) / 2;
          if (polygonContains(polygon, x, y)) inside++;
        }
        if (inside >= 6) nodes.add(node.id);
        continue;
      }
      final placement = ink.placement(frame);
      final picked = [
        for (final (i, stroke) in ink.strokes.indexed)
          if (mostlyInside(placement.strokeToCanvas(stroke).points, polygon)) i,
      ];
      if (picked.isEmpty) continue;
      if (picked.length == ink.strokes.length) {
        nodes.add(node.id);
      } else {
        strokes.addAll([for (final i in picked) (node: node.id, index: i)]);
      }
    }
    return (nodes: nodes, strokes: strokes);
  }

  /// [pick] kept, on a paper canvas, to what is on the page nearest [start] (where the
  /// selection started: [PaperPageOf.pageOf] of each card, group and stroke; a drawing on two
  /// pages gives its strokes on this one). As it is on an endless canvas.
  StrokePick onPageOf(StrokePick pick, CanvasPoint start) {
    final paper = this.paper;
    if (paper == null) return pick;
    final page = paper.nearestPage(start.y);
    final nodes = <String>{}, strokes = <StrokeRef>{};
    bool here(CanvasRect? r) => r != null && paper.pageOf(r) == page;
    for (final id in pick.nodes) {
      final node = this.node(id);
      if (node == null) continue;
      if (node.ink == null) {
        if (here(node.frame)) nodes.add(id);
        continue;
      }
      final mine = strokesOf(id),
          kept = {
            for (final r in mine)
              if (here(placedStroke(r)?.bounds)) r,
          };
      if (kept.length == mine.length) {
        nodes.add(id);
      } else {
        strokes.addAll(kept);
      }
    }
    strokes.addAll(pick.strokes.where((r) => here(placedStroke(r)?.bounds)));
    return (nodes: nodes, strokes: strokes);
  }
}

CanvasRect _bounds(List<CanvasPoint> points) {
  var (l, t, r, b) = (points.first.x, points.first.y, points.first.x, points.first.y);
  for (final p in points) {
    l = math.min(l, p.x);
    t = math.min(t, p.y);
    r = math.max(r, p.x);
    b = math.max(b, p.y);
  }
  return CanvasRect.fromLTRB(l, t, r, b);
}
