import 'package:json_canvas/json_canvas.dart';

import 'board_selection.dart';

// Arrows pulled on the board (CANVAS.md §3), in canvas points: out of a card's side dot, or one end
// of the selected arrow moved to another card. Pure: the input feeds the pointer, the board applies
// [finishPull].

/// What is being pulled.
sealed class PullSource {
  const PullSource();
}

/// A new arrow out of [from]'s [side].
final class NewArrow extends PullSource {
  const NewArrow(this.from, this.side);
  final String from;
  final CanvasSide side;
}

/// The start ([atStart]) or the end of arrow [edge], to re-attach it.
final class ArrowEnd extends PullSource {
  const ArrowEnd(this.edge, {required this.atStart});
  final String edge;
  final bool atStart;
}

/// A pull in progress: its free end at [point], over [target] when it would connect there.
final class Pull {
  const Pull(this.source, this.point, [this.target]);
  final PullSource source;
  final CanvasPoint point;
  final ({String node, CanvasSide side})? target;
}

/// How far a side dot sits out of its card, on the screen.
const double dotOffset = 16;

/// The node whose side dots show: the one selected card or group, or the one under a mouse
/// when nothing else is selected. None while a card's text is edited, nor for a card that shows
/// more than its size (More).
CanvasNode? connectableNode(CanvasDoc doc, BoardState board) {
  if (board.editing != null || board.labelEditing != null) return null;
  final s = board.selection;
  if (s.nodes.length == 1 && s.count == 1) {
    final node = doc.node(s.nodes.single);
    return node == null || node.isInk || board.overflow.isOpen(node.id) ? null : node;
  }
  final hovered = board.hovered;
  if (s.isEmpty && hovered != null) {
    final node = doc.node(hovered);
    if (node != null && !node.isInk && !board.overflow.isOpen(hovered)) return node;
  }
  return null;
}

/// The side dots of [frame], [offset] canvas points out, in `CanvasSide.values` order.
List<CanvasPoint> dotsOf(CanvasRect frame, double offset) => [
  for (final side in CanvasSide.values) side.anchor(frame) + side.normal * offset,
];

/// The node at the pulled arrow's fixed end.
String? fixedNode(CanvasDoc doc, PullSource source) => switch (source) {
  NewArrow(:final from) => from,
  ArrowEnd(:final edge, atStart: true) => doc.edge(edge)?.toNode,
  ArrowEnd(:final edge) => doc.edge(edge)?.fromNode,
};

/// The card side the fixed end sits on.
({CanvasRect frame, CanvasSide side})? _anchor(CanvasDoc doc, PullSource source) {
  final id = fixedNode(doc, source);
  final node = id == null ? null : doc.node(id);
  if (node == null) return null;
  switch (source) {
    case NewArrow(:final side):
      return (frame: node.frame, side: side);
    case ArrowEnd(:final edge, :final atStart):
      final e = doc.edge(edge);
      final route = e == null ? null : doc.routeFor(e);
      if (route == null) return null;
      return (frame: node.frame, side: atStart ? (route.toSide ?? CanvasSide.left) : route.fromSide);
  }
}

/// [pull] with its free end at [point]: over a card (or the smallest group) other than the
/// fixed one it targets the side near the pointer, or, in the middle half of the card, the
/// side that makes the shortest arrow.
Pull pullTo(CanvasDoc doc, Pull pull, CanvasPoint point) {
  final node = doc.connectable(point, excluding: fixedNode(doc, pull.source));
  if (node == null) return Pull(pull.source, point);
  final f = node.frame;
  final middle = CanvasRect(f.left + f.width / 4, f.top + f.height / 4, f.width / 2, f.height / 2);
  var side = CanvasSide.nearest(f, point);
  final anchor = _anchor(doc, pull.source);
  if (middle.contains(point) && anchor != null) {
    side = EdgeRoute.between(anchor.frame, anchor.side, f, null).toSide ?? side;
  }
  return Pull(pull.source, point, (node: node.id, side: side));
}

/// The curve to draw while pulling (from the fixed end; to the target, else the pointer).
EdgeRoute? pullRoute(CanvasDoc doc, Pull pull) {
  final anchor = _anchor(doc, pull.source);
  if (anchor == null) return null;
  final target = pull.target;
  final to = target == null ? null : doc.node(target.node);
  if (target != null && to != null) {
    return EdgeRoute.between(anchor.frame, anchor.side, to.frame, target.side);
  }
  return EdgeRoute.toPoint(anchor.frame, anchor.side, pull.point);
}

/// What letting go of [pull] does: the board after it, what to select, and the card to edit
/// (an arrow dropped on the board makes a connected text card there). Null: nothing.
({CanvasDoc doc, CanvasSelection select, String? edit})? finishPull(CanvasDoc doc, Pull pull) {
  final target = pull.target;
  switch (pull.source) {
    case NewArrow(:final from, :final side):
      if (target != null) {
        final made = doc.connect(from, side, target.node, target.side);
        if (made == null) return null;
        return (doc: made.doc, select: CanvasSelection(edges: {made.id}), edit: null);
      }
      final origin = doc.node(from);
      if (origin == null || side.anchor(origin.frame).distanceTo(pull.point) <= 40) return null;
      final card = _cardAt(pull.point, _opposite(side));
      final made = doc.add(card).connect(from, side, card.id, _opposite(side));
      if (made == null) return null;
      return (doc: made.doc, select: CanvasSelection(nodes: {card.id}), edit: card.id);
    case ArrowEnd(:final edge, :final atStart):
      if (target == null || doc.edge(edge) == null) return null;
      final next = doc.updateEdge(
        edge,
        (e) => atStart ? e.withFrom(target.node, target.side) : e.withTo(target.node, target.side),
      );
      return (doc: next, select: CanvasSelection(edges: {edge}), edit: null);
  }
}

CanvasSide _opposite(CanvasSide side) => switch (side) {
  CanvasSide.top => CanvasSide.bottom,
  CanvasSide.bottom => CanvasSide.top,
  CanvasSide.left => CanvasSide.right,
  CanvasSide.right => CanvasSide.left,
};

/// A new text card whose [entry] side sits at [point].
CanvasNode _cardAt(CanvasPoint point, CanvasSide entry) {
  const size = CanvasMetrics.textCardSize;
  final (x, y) = switch (entry) {
    CanvasSide.top => (point.x - size.width / 2, point.y),
    CanvasSide.bottom => (point.x - size.width / 2, point.y - size.height),
    CanvasSide.left => (point.x, point.y - size.height / 2),
    CanvasSide.right => (point.x - size.width, point.y - size.height / 2),
  };
  return CanvasNode(
    content: const TextContent(''),
    frame: CanvasRect(x.roundToDouble(), y.roundToDouble(), size.width, size.height),
  );
}

/// The ends of [edge] as drawn, or null when it doesn't route.
(CanvasPoint, CanvasPoint)? endsOf(CanvasDoc doc, String edge) {
  final e = doc.edge(edge);
  final route = e == null ? null : doc.routeFor(e);
  return route == null ? null : (route.start, route.end);
}
