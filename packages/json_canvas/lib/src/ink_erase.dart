import 'dart:math' as math;
import 'dart:typed_data';

import 'editing.dart';
import 'geometry.dart';
import 'ink.dart';
import 'model.dart';
import 'stroke_editing.dart';

// The eraser that takes away only the ink it touches (CANVAS.md §3 "Eraser"): a stroke it
// crosses is cut into what is left of it, each part a stroke of its own with the same pen,
// color and width; the Object Eraser takes whole strokes (`eraseStrokes`).

/// What is left of a stroke's `x, y, pressure` [points] after a round eraser at ([cx], [cy])
/// takes away every point closer than [reach]: the parts outside it, in order, each cut where
/// it crosses the ring (the point there interpolated, its pressure too). Null when the eraser
/// doesn't reach the stroke; empty when it takes all of it.
List<Float64List>? cutAround(Float64List points, double cx, double cy, double reach) {
  final n = points.length ~/ 3;
  if (n == 0) return null;
  final r2 = reach * reach;
  var near = false;
  for (var i = 0; i < n && !near; i++) {
    // A quick look first: a point inside the ring's square, or a segment crossing near it.
    final x = points[3 * i], y = points[3 * i + 1];
    near = (x - cx).abs() < reach && (y - cy).abs() < reach;
    if (!near && i + 1 < n) near = _span(points, i, cx, cy, r2) != null;
  }
  if (!near) return null;
  if (n == 1) {
    final dx = points[0] - cx, dy = points[1] - cy;
    return dx * dx + dy * dy < r2 ? const [] : null;
  }
  final parts = <Float64List>[];
  var part = <double>[];
  var touched = false;
  void push(int i, [double t = 0]) {
    if (t == 0) {
      part.addAll([points[3 * i], points[3 * i + 1], points[3 * i + 2]]);
      return;
    }
    final a = 3 * i, b = a + 3;
    for (var k = 0; k < 3; k++) {
      part.add(points[a + k] + (points[b + k] - points[a + k]) * t);
    }
  }

  void close() {
    if (part.length >= 6) parts.add(Float64List.fromList(part));
    part = <double>[];
  }

  for (var i = 0; i + 1 < n; i++) {
    final span = _span(points, i, cx, cy, r2);
    if (span == null) {
      if (part.isEmpty) push(i);
      push(i + 1);
      continue;
    }
    touched = true;
    final (t0, t1) = span;
    if (t0 > 0) {
      if (part.isEmpty) push(i);
      push(i, t0);
    }
    close();
    if (t1 < 1) {
      push(i, t1);
      push(i + 1);
    }
  }
  close();
  return touched ? parts : null;
}

/// The stretch (t0 < t1 within 0…1) of segment [i] → [i] + 1 closer than √[r2] to ([cx],
/// [cy]); null when none of it is.
(double, double)? _span(Float64List p, int i, double cx, double cy, double r2) {
  final ax = p[3 * i], ay = p[3 * i + 1], dx = p[3 * i + 3] - ax, dy = p[3 * i + 4] - ay;
  final fx = ax - cx, fy = ay - cy;
  final a = dx * dx + dy * dy, c = fx * fx + fy * fy - r2;
  if (a < 1e-12) return c < 0 ? (0, 1) : null;
  final b = 2 * (fx * dx + fy * dy), disc = b * b - 4 * a * c;
  if (disc <= 0) return null;
  final root = math.sqrt(disc);
  final t0 = math.max(0.0, (-b - root) / (2 * a)), t1 = math.min(1.0, (-b + root) / (2 * a));
  return t0 < t1 ? (t0, t1) : null;
}

extension InkErasing on CanvasDoc {
  /// Takes away the ink within [radius] of a canvas point, cutting each stroke it crosses into
  /// what is left of it (the Eraser; the Object Eraser is [eraseStrokes]). Drawings left
  /// empty go, with their arrows. Null when nothing was erased.
  CanvasDoc? eraseInk(CanvasPoint point, double radius) {
    final changed = <String, Map<int, List<InkStroke>>>{};
    for (final node in nodes) {
      final ink = node.ink;
      if (ink == null || !node.frame.inset(-radius, -radius).contains(point)) continue;
      final placement = ink.placement(node.frame);
      for (final (i, stroke) in ink.strokes.indexed) {
        final placed = placement.strokeToCanvas(stroke);
        final bounds = placed.bounds;
        if (bounds == null || !bounds.inset(-radius, -radius).contains(point)) continue;
        final parts = cutAround(placed.points, point.x, point.y, radius + placed.width / 2);
        if (parts == null) continue;
        (changed[node.id] ??= {})[i] = [
          for (final part in parts)
            InkStroke(
              tool: stroke.tool,
              color: stroke.color,
              width: stroke.width,
              points: placement.pointsFromCanvas(part),
              recorded: stroke.recorded,
            ).quantized,
        ];
      }
    }
    if (changed.isEmpty) return null;
    final list = <CanvasNode>[], emptied = <String>{};
    for (final node in nodes) {
      final replaced = changed[node.id];
      if (replaced == null) {
        list.add(node);
      } else if (node.withStrokesReplaced(replaced) case final rest?) {
        list.add(rest);
      } else {
        emptied.add(node.id);
      }
    }
    final doc = copyWith(nodes: list);
    return emptied.isEmpty ? doc : doc.remove(nodes: emptied);
  }
}
