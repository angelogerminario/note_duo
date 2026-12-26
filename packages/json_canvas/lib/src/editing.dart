import 'dart:math' as math;

import 'canvas_geometry.dart';
import 'geometry.dart';
import 'ink.dart';
import 'ink_geometry.dart';
import 'model.dart';
import 'stroke_editing.dart';

// Every change the canvas UI makes to a document. Each returns a new document; operations that
// create something also return its id.

abstract final class CanvasMetrics {
  static const grid = 20.0;
  static const minimumCardSize = CanvasSize(60, 40);
  static const minimumInkSize = CanvasSize(8, 8);
  static const textCardSize = CanvasSize(260, 120);
  static const fileCardSize = CanvasSize(400, 400);
  static const linkCardSize = CanvasSize(480, 360);
  static const groupSize = CanvasSize(400, 300);
  static const groupPadding = 20.0;

  /// A new stroke this close to a drawing becomes part of it.
  static const inkJoinDistance = 24.0;
}

enum CanvasAlignment { left, centerX, right, top, centerY, bottom }

extension CanvasEditing on CanvasDoc {
  // MARK: Adding and removing

  /// Adds a node where its kind belongs in the stack: groups under everything, the rest on top.
  CanvasDoc add(CanvasNode node) {
    final list = [...nodes];
    if (node.isGroup) {
      final firstNonGroup = list.indexWhere((n) => !n.isGroup);
      list.insert(firstNonGroup < 0 ? list.length : firstNonGroup, node);
    } else {
      list.add(node);
    }
    return copyWith(nodes: list);
  }

  /// Removes nodes (and the arrows attached to them) and arrows.
  CanvasDoc remove({Set<String> nodes = const {}, Set<String> edges = const {}}) => copyWith(
        nodes: this.nodes.where((n) => !nodes.contains(n.id)),
        edges: this.edges.where(
              (e) => !edges.contains(e.id) && !nodes.contains(e.fromNode) && !nodes.contains(e.toNode),
            ),
      );

  CanvasDoc update(String id, CanvasNode Function(CanvasNode node) change) =>
      copyWith(nodes: [for (final n in nodes) n.id == id ? change(n) : n]);

  CanvasDoc updateEdge(String id, CanvasEdge Function(CanvasEdge edge) change) =>
      copyWith(edges: [for (final e in edges) e.id == id ? change(e) : e]);

  CanvasDoc _updateAll(Set<String> ids, CanvasNode Function(CanvasNode node) change) =>
      copyWith(nodes: [for (final n in nodes) ids.contains(n.id) ? change(n) : n]);

  // MARK: Moving and sizing

  /// Moves exactly these nodes (use [CanvasQueries.movingSet] first to carry group contents).
  CanvasDoc move(Set<String> ids, double dx, double dy) {
    if (dx == 0 && dy == 0) return this;
    return _updateAll(ids, (n) => n.copyWith(frame: n.frame.translate(dx, dy)));
  }

  CanvasDoc resize(String id, CanvasRect frame) => update(id, (node) {
        final minimum = node.isInk ? CanvasMetrics.minimumInkSize : CanvasMetrics.minimumCardSize;
        return node.copyWith(
          frame: CanvasRect(
            frame.left,
            frame.top,
            math.max(minimum.width, frame.width),
            math.max(minimum.height, frame.height),
          ),
        );
      });

  CanvasDoc align(Set<String> ids, CanvasAlignment alignment) {
    final box = boundsOf(ids);
    if (box == null) return this;
    return _updateAll(ids, (n) {
      final f = n.frame;
      return n.copyWith(
        frame: switch (alignment) {
          CanvasAlignment.left => f.moveTo(box.left, f.top),
          CanvasAlignment.centerX => f.moveTo((box.centerX - f.width / 2).roundToDouble(), f.top),
          CanvasAlignment.right => f.moveTo(box.right - f.width, f.top),
          CanvasAlignment.top => f.moveTo(f.left, box.top),
          CanvasAlignment.centerY => f.moveTo(f.left, (box.centerY - f.height / 2).roundToDouble()),
          CanvasAlignment.bottom => f.moveTo(f.left, box.bottom - f.height),
        },
      );
    });
  }

  // MARK: Stacking

  CanvasDoc bringToFront(Set<String> ids) => copyWith(
        nodes: [...nodes.where((n) => !ids.contains(n.id)), ...nodes.where((n) => ids.contains(n.id))],
      );

  CanvasDoc sendToBack(Set<String> ids) => copyWith(
        nodes: [...nodes.where((n) => ids.contains(n.id)), ...nodes.where((n) => !ids.contains(n.id))],
      );

  // MARK: Copies

  /// The nodes with [ids] and the arrows between them, as a canvas of their own (for the
  /// pasteboard).
  CanvasDoc fragment(Set<String> ids) =>
      CanvasDoc(nodes: nodes.where((n) => ids.contains(n.id)), edges: edgesWithin(ids));

  /// Adds another canvas's nodes and arrows under new ids, moved by ([dx], [dy]).
  ({CanvasDoc doc, List<String> ids}) insert(CanvasDoc fragment, {double dx = 0, double dy = 0}) {
    final newIds = <String, String>{};
    var doc = this;
    for (final node in fragment.nodes) {
      final id = CanvasId.make();
      newIds[node.id] = id;
      doc = doc.add(node.copyWith(id: id, frame: node.frame.translate(dx, dy)));
    }
    final edges = [...doc.edges];
    for (final edge in fragment.edges) {
      final from = newIds[edge.fromNode], to = newIds[edge.toNode];
      if (from == null || to == null) continue;
      edges.add(edge.copyWith(id: CanvasId.make(), fromNode: from, toNode: to));
    }
    return (doc: doc.copyWith(edges: edges), ids: [for (final node in fragment.nodes) newIds[node.id]!]);
  }

  ({CanvasDoc doc, List<String> ids}) duplicate(
    Set<String> ids, {
    double dx = CanvasMetrics.grid,
    double dy = CanvasMetrics.grid,
  }) =>
      insert(fragment(movingSet(ids)), dx: dx, dy: dy);

  // MARK: Arrows

  /// Connects two nodes; null when one is missing or they are the same. An identical arrow
  /// isn't added twice (its id is returned).
  ({CanvasDoc doc, String id})? connect(String from, CanvasSide? fromSide, String to, CanvasSide? toSide) {
    if (from == to || node(from) == null || node(to) == null) return null;
    for (final e in edges) {
      if (e.fromNode == from && e.toNode == to && e.fromSide == fromSide && e.toSide == toSide) {
        return (doc: this, id: e.id);
      }
    }
    final edge = CanvasEdge(fromNode: from, fromSide: fromSide, toNode: to, toSide: toSide);
    return (doc: copyWith(edges: [...edges, edge]), id: edge.id);
  }

  // MARK: Groups

  /// Puts a group around nodes; null when none of them exists.
  ({CanvasDoc doc, String id})? group(Set<String> ids, {String? label}) {
    final box = boundsOf(movingSet(ids));
    if (box == null) return null;
    const pad = CanvasMetrics.groupPadding;
    final node = CanvasNode(content: GroupContent(label: label), frame: box.inset(-pad, -pad));
    return (doc: add(node), id: node.id);
  }

  // MARK: Colors

  /// Colors cards, groups and arrows; a drawing's color is its strokes'.
  CanvasDoc setColor(CanvasColor? color, {Set<String> nodes = const {}, Set<String> edges = const {}}) => copyWith(
        nodes: [
          for (final n in this.nodes)
            if (!nodes.contains(n.id))
              n
            else if (n.ink case final ink?)
              n.copyWith(content: InkContent(ink.copyWith(strokes: [for (final s in ink.strokes) s.withColor(color)])))
            else
              n.withColor(color),
        ],
        edges: [for (final e in this.edges) edges.contains(e.id) ? e.withColor(color) : e],
      );

  // MARK: Ink

  /// Adds a stroke given in canvas coordinates. It joins the drawing it touches (or is near),
  /// otherwise it starts a new drawing. Null for a stroke without points.
  ({CanvasDoc doc, String id})? addStroke(InkStroke stroke, {double joinDistance = CanvasMetrics.inkJoinDistance}) {
    final strokeBounds = stroke.bounds;
    if (strokeBounds == null) return null;
    final index = nodes.lastIndexWhere(
      (n) => n.isInk && n.frame.inset(-joinDistance, -joinDistance).intersects(strokeBounds),
    );
    if (index < 0) {
      final frame = strokeBounds.integral;
      final node = CanvasNode(
        content: InkContent(InkDrawing(reference: frame, strokes: [stroke.quantized])),
        frame: frame,
      );
      return (doc: add(node), id: node.id);
    }
    final list = [...nodes];
    list[index] = nodes[index].withStrokesAdded([stroke]);
    return (doc: copyWith(nodes: list), id: nodes[index].id);
  }

  /// Removes the strokes within [radius] of a canvas point; drawings left empty go, with their
  /// arrows. Null when nothing was erased.
  CanvasDoc? eraseStrokes(CanvasPoint point, double radius) {
    final hits = <StrokeRef>[];
    for (final node in nodes) {
      final ink = node.ink;
      if (ink == null || !node.frame.inset(-radius, -radius).contains(point)) continue;
      final placement = ink.placement(node.frame);
      for (final (i, stroke) in ink.strokes.indexed) {
        final placed = placement.strokeToCanvas(stroke);
        final bounds = placed.bounds;
        if (bounds == null || !bounds.inset(-radius, -radius).contains(point)) continue;
        if (InkGeometry.distanceToStroke(point, placed) <= radius + placed.width / 2) {
          hits.add((node: node.id, index: i));
        }
      }
    }
    return hits.isEmpty ? null : removeStrokes(hits);
  }
}
