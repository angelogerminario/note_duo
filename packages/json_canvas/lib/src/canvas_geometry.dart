import 'dart:math' as math;

import 'geometry.dart';
import 'ink_geometry.dart';
import 'model.dart';

// Where arrows run, what is under a point, what a rectangle selects, snapping, fitting.

/// The curve of an arrow: a cubic Bézier from one card side to another.
final class EdgeRoute {
  const EdgeRoute({
    required this.start,
    required this.control1,
    required this.control2,
    required this.end,
    required this.fromSide,
    this.toSide,
  });

  /// A route between two cards. Sides left null are chosen to make the arrow shortest.
  factory EdgeRoute.between(CanvasRect from, CanvasSide? fromSide, CanvasRect to, CanvasSide? toSide) {
    (CanvasSide, CanvasSide, double)? best;
    for (final a in fromSide == null ? CanvasSide.values : [fromSide]) {
      for (final b in toSide == null ? CanvasSide.values : [toSide]) {
        final p = a.anchor(from), q = b.anchor(to);
        // Leaving a card towards the other one is preferred over going around it.
        final n = a.normal, m = b.normal;
        final away = (q.x - p.x) * n.x + (q.y - p.y) * n.y < 0 ? 40.0 : 0.0;
        final into = (p.x - q.x) * m.x + (p.y - q.y) * m.y < 0 ? 40.0 : 0.0;
        final cost = p.distanceTo(q) + away + into;
        if (best == null || cost < best.$3) best = (a, b, cost);
      }
    }
    final (a, b, _) = best ?? (CanvasSide.right, CanvasSide.left, 0.0);
    final p = a.anchor(from), q = b.anchor(to);
    final reach = _controlReach(p, q);
    return EdgeRoute(
      start: p,
      control1: p + a.normal * reach,
      control2: q + b.normal * reach,
      end: q,
      fromSide: a,
      toSide: b,
    );
  }

  /// A route from a card side to a free point (an arrow being pulled).
  factory EdgeRoute.toPoint(CanvasRect rect, CanvasSide side, CanvasPoint point) {
    final p = side.anchor(rect);
    return EdgeRoute(
      start: p,
      control1: p + side.normal * _controlReach(p, point),
      control2: point,
      end: point,
      fromSide: side,
    );
  }

  final CanvasPoint start, control1, control2, end;
  final CanvasSide fromSide;

  /// Null while an arrow is being pulled and its end is free.
  final CanvasSide? toSide;

  static double _controlReach(CanvasPoint a, CanvasPoint b) => (a.distanceTo(b) / 2).clamp(30.0, 200.0);

  CanvasPoint pointAt(double t) {
    final u = 1 - t;
    final a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t;
    return CanvasPoint(
      a * start.x + b * control1.x + c * control2.x + d * end.x,
      a * start.y + b * control1.y + c * control2.y + d * end.y,
    );
  }

  /// Where the label sits.
  CanvasPoint get middle => pointAt(0.5);

  List<CanvasPoint> polyline({int segments = 24}) => [for (var i = 0; i <= segments; i++) pointAt(i / segments)];

  double distanceTo(CanvasPoint p) {
    final line = polyline();
    var best = double.infinity;
    for (var i = 0; i < line.length - 1; i++) {
      best = math.min(best, distanceToSegment(p, line[i], line[i + 1]));
    }
    return best;
  }

  /// The box around the curve's control polygon (which holds the curve).
  CanvasRect get bounds {
    final xs = [start.x, control1.x, control2.x, end.x], ys = [start.y, control1.y, control2.y, end.y];
    return CanvasRect.fromLTRB(xs.reduce(math.min), ys.reduce(math.min), xs.reduce(math.max), ys.reduce(math.max));
  }

  /// The triangle of an arrowhead at the end (or the start): tip, then the two base corners.
  List<CanvasPoint> arrowHead({required bool atStart, double length = 12, double width = 10}) {
    final tip = atStart ? start : end;
    var toward = atStart ? control1 : control2;
    if (toward.distanceTo(tip) < 0.01) toward = atStart ? end : start;
    final angle = math.atan2(toward.y - tip.y, toward.x - tip.x);
    final base = CanvasPoint(tip.x + math.cos(angle) * length, tip.y + math.sin(angle) * length);
    final nx = -math.sin(angle) * width / 2, ny = math.cos(angle) * width / 2;
    return [tip, CanvasPoint(base.x + nx, base.y + ny), CanvasPoint(base.x - nx, base.y - ny)];
  }
}

/// What a tap lands on.
sealed class CanvasHit {
  const CanvasHit(this.id);
  final String id;
}

/// A card, a group or a drawing; on a drawing, a [StrokeHit].
final class NodeHit extends CanvasHit {
  const NodeHit(super.id);
  @override
  bool operator ==(Object other) => other is NodeHit && other is! StrokeHit && other.id == id;
  @override
  int get hashCode => Object.hash('node', id);
  @override
  String toString() => 'NodeHit($id)';
}

/// A stroke of drawing [id]: the one at [index] of its strokes.
final class StrokeHit extends NodeHit {
  const StrokeHit(super.id, this.index);
  final int index;

  /// The stroke, as a selection holds it.
  ({String node, int index}) get stroke => (node: id, index: index);

  @override
  bool operator ==(Object other) => other is StrokeHit && other.id == id && other.index == index;
  @override
  int get hashCode => Object.hash('stroke', id, index);
  @override
  String toString() => 'StrokeHit($id, $index)';
}

final class EdgeHit extends CanvasHit {
  const EdgeHit(super.id);
  @override
  bool operator ==(Object other) => other is EdgeHit && other.id == id;
  @override
  int get hashCode => Object.hash('edge', id);
  @override
  String toString() => 'EdgeHit($id)';
}

extension CanvasQueries on CanvasDoc {
  /// How tall the title strip of a card (inside its top) or of a group (over its top) is, in
  /// canvas points: the [header] an app draws it (a fixed height on screen, so it changes with
  /// the zoom), at most a third of [frame]'s height.
  static double stripHeight(CanvasRect frame, double header) => math.min(header, frame.height / 3);

  /// [node] as an app draws it: a named group's frame grown up by its title strip, which sits
  /// over the frame's top so it never covers the cards inside; any other node's frame. The
  /// file keeps the frame.
  static CanvasRect drawnFrame(CanvasNode node, double header) {
    final frame = node.frame;
    final named = switch (node.content) {
      GroupContent(:final label?) => label.isNotEmpty,
      _ => false,
    };
    if (!named) return frame;
    final strip = stripHeight(frame, header);
    return CanvasRect(frame.left, frame.top - strip, frame.width, frame.height + strip);
  }

  EdgeRoute? routeFor(CanvasEdge edge) {
    final from = node(edge.fromNode), to = node(edge.toNode);
    if (from == null || to == null) return null;
    return EdgeRoute.between(from.frame, edge.fromSide, to.frame, edge.toSide);
  }

  /// What a tap at [point] lands on: strokes (on the ink itself, the nearest of the top
  /// drawing), then cards (top first), arrows, then groups (their border, or the title strip
  /// over the top of a named one, [header] tall as [stripHeight] — the inside belongs to the
  /// background).
  CanvasHit? hit(CanvasPoint point, {required double tolerance, double header = 0}) {
    for (final node in nodes.reversed) {
      if (!node.isInk || !node.frame.inset(-tolerance, -tolerance).contains(point)) continue;
      if (strokeAt(point, node, tolerance: tolerance) case final index?) return StrokeHit(node.id, index);
    }
    for (final node in nodes.reversed) {
      if (node.isCard && node.frame.contains(point)) return NodeHit(node.id);
    }
    for (final edge in edges.reversed) {
      final route = routeFor(edge);
      if (route == null || !route.bounds.inset(-tolerance, -tolerance).contains(point)) continue;
      if (route.distanceTo(point) <= tolerance) return EdgeHit(edge.id);
    }
    // Small groups first: a group inside another stays reachable.
    final groups = nodes.where((n) => n.isGroup).toList()..sort((a, b) => a.frame.area.compareTo(b.frame.area));
    for (final group in groups) {
      final outer = drawnFrame(group, header).inset(-tolerance, -tolerance);
      if (outer.contains(point) && !group.frame.inset(tolerance, tolerance).contains(point)) return NodeHit(group.id);
    }
    return null;
  }

  /// The top card or the smallest group whose box holds [point] (where an arrow can be dropped).
  CanvasNode? connectable(CanvasPoint point, {String? excluding, double margin = 0}) {
    for (final node in nodes.reversed) {
      if (node.isCard && node.id != excluding && node.frame.inset(-margin, -margin).contains(point)) return node;
    }
    CanvasNode? best;
    for (final node in nodes) {
      if (node.isGroup && node.id != excluding && node.frame.contains(point)) {
        if (best == null || node.frame.area < best.frame.area) best = node;
      }
    }
    return best;
  }

  /// The stroke of drawing [node] nearest to [point], within [tolerance] of its edge (the top
  /// one of strokes as near); null for none.
  int? strokeAt(CanvasPoint point, CanvasNode node, {required double tolerance}) {
    final ink = node.ink;
    if (ink == null) return null;
    final placement = ink.placement(node.frame);
    int? best;
    var nearest = tolerance;
    for (var i = ink.strokes.length - 1; i >= 0; i--) {
      final placed = placement.strokeToCanvas(ink.strokes[i]);
      final bounds = placed.bounds;
      if (bounds == null || !bounds.inset(-tolerance, -tolerance).contains(point)) continue;
      final d = math.max(0.0, InkGeometry.distanceToStroke(point, placed) - placed.width / 2);
      if (d < nearest || (best == null && d <= nearest)) {
        best = i;
        nearest = d;
      }
    }
    return best;
  }

  /// Arrows whose two cards are both in [ids].
  List<CanvasEdge> edgesWithin(Set<String> ids) =>
      [for (final e in edges) if (ids.contains(e.fromNode) && ids.contains(e.toNode)) e];

  /// What a group carries when it moves: nodes that lie fully inside it.
  List<String> contentsOfGroup(String id) {
    final group = node(id);
    if (group == null || !group.isGroup) return const [];
    return [for (final n in nodes) if (n.id != id && group.frame.containsRect(n.frame)) n.id];
  }

  /// [ids] plus everything inside the groups among them.
  Set<String> movingSet(Set<String> ids) => {...ids, for (final id in ids) ...contentsOfGroup(id)};

  CanvasRect? boundsOf(Set<String> ids) => unionOf([for (final n in nodes) if (ids.contains(n.id)) n.frame]);
}

// MARK: Snapping

final class CanvasSnapGuide {
  const CanvasSnapGuide({required this.isVertical, required this.position, required this.from, required this.to});

  /// True: a vertical line at x = [position]; false: a horizontal line at y = [position].
  final bool isVertical;
  final double position, from, to;

  @override
  bool operator ==(Object other) =>
      other is CanvasSnapGuide &&
      other.isVertical == isVertical &&
      other.position == position &&
      other.from == from &&
      other.to == to;
  @override
  int get hashCode => Object.hash(isVertical, position, from, to);
}

abstract final class CanvasSnap {
  /// How far to nudge a moving box so it lines up: with other boxes' edges and centers first
  /// (within [tolerance]), otherwise with the grid.
  static ({double dx, double dy, List<CanvasSnapGuide> guides}) move(
    CanvasRect rect, {
    required List<CanvasRect> others,
    double? grid,
    required double tolerance,
  }) {
    final guides = <CanvasSnapGuide>[];
    final dx = _axis([rect.left, rect.centerX, rect.right], others, true, rect, grid, rect.left, tolerance, guides);
    final dy = _axis([rect.top, rect.centerY, rect.bottom], others, false, rect, grid, rect.top, tolerance, guides);
    return (dx: dx, dy: dy, guides: guides);
  }

  /// Snaps one coordinate of a moving edge (resizing); [spanStart]…[spanEnd] is the edge's extent.
  static ({double value, CanvasSnapGuide? guide}) edge(
    double value, {
    required bool vertical,
    required double spanStart,
    required double spanEnd,
    required List<CanvasRect> others,
    double? grid,
    required double tolerance,
  }) {
    final guides = <CanvasSnapGuide>[];
    final rect = vertical
        ? CanvasRect(value, spanStart, 0, spanEnd - spanStart)
        : CanvasRect(spanStart, value, spanEnd - spanStart, 0);
    final d = _axis([value], others, vertical, rect, grid, value, tolerance, guides);
    return (value: value + d, guide: guides.firstOrNull);
  }

  static double _axis(List<double> moving, List<CanvasRect> others, bool vertical, CanvasRect rect, double? grid,
      double gridValue, double tolerance, List<CanvasSnapGuide> guides) {
    (double delta, double line, CanvasRect other)? best;
    for (final other in others) {
      final lines = vertical ? [other.left, other.centerX, other.right] : [other.top, other.centerY, other.bottom];
      for (final value in moving) {
        for (final line in lines) {
          final delta = line - value;
          if (delta.abs() <= tolerance && (best == null || delta.abs() < best.$1.abs())) best = (delta, line, other);
        }
      }
    }
    if (best case (final delta, final line, final other)) {
      guides.add(vertical
          ? CanvasSnapGuide(
              isVertical: true, position: line, from: math.min(rect.top, other.top), to: math.max(rect.bottom, other.bottom))
          : CanvasSnapGuide(
              isVertical: false, position: line, from: math.min(rect.left, other.left), to: math.max(rect.right, other.right)));
      return delta;
    }
    if (grid != null && grid > 0) return (gridValue / grid).roundToDouble() * grid - gridValue;
    return 0;
  }
}

// MARK: Viewport

abstract final class CanvasViewport {
  /// The zoom, and the canvas point at the view's center, that show [rect] whole with [padding].
  static ({double zoom, CanvasPoint center}) fit(
    CanvasRect rect,
    CanvasSize viewSize, {
    required double padding,
    required double minZoom,
    required double maxZoom,
  }) {
    final w = math.max(1.0, viewSize.width - 2 * padding), h = math.max(1.0, viewSize.height - 2 * padding);
    final zoom = math.min(w / math.max(1.0, rect.width), h / math.max(1.0, rect.height));
    return (zoom: zoom.clamp(minZoom, maxZoom), center: rect.center);
  }
}
