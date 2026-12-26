import 'dart:math' as math;

import 'package:json_canvas/json_canvas.dart';

// What a drag does to the board, in canvas points: moving a selection with snapping, resizing one
// node from a corner. Pure: the input feeds them the board as the drag began and the pointer's
// travel.

/// The four corners of [r]: 0 top-left, 1 top-right, 2 bottom-right, 3 bottom-left.
List<CanvasPoint> cornersOf(CanvasRect r) => [
  CanvasPoint(r.left, r.top),
  CanvasPoint(r.right, r.top),
  CanvasPoint(r.right, r.bottom),
  CanvasPoint(r.left, r.bottom),
];

/// Boxes a moving or resized node lines up with: the other cards and groups in [visible].
List<CanvasRect> snapTargets(CanvasDoc doc, Set<String> excluding, CanvasRect visible) => [
  for (final n in doc.nodes)
    if (!excluding.contains(n.id) && !n.isInk && n.frame.intersects(visible)) n.frame,
];

/// [ids] (the moving set: groups carry their contents) moved by [dx], [dy] from [start], the
/// selection's [box] snapped to the others' edges and centers, else to the grid.
({CanvasDoc doc, List<CanvasSnapGuide> guides}) moveBy(
  CanvasDoc start,
  Set<String> ids,
  CanvasRect box,
  double dx,
  double dy, {
  required List<CanvasRect> others,
  required double tolerance,
  double? grid = CanvasMetrics.grid,
}) {
  final snap = CanvasSnap.move(box.translate(dx, dy), others: others, grid: grid, tolerance: tolerance);
  return (doc: start.move(ids, dx + snap.dx, dy + snap.dy), guides: snap.guides);
}

/// Node [id] of [start] resized by dragging [corner] of its [frame] by [dx], [dy]: the
/// opposite corner stays; edges snap; a card keeps its minimum size; a drawing keeps its
/// proportions.
({CanvasDoc doc, List<CanvasSnapGuide> guides}) resizeBy(
  CanvasDoc start,
  String id,
  int corner,
  CanvasRect frame,
  double dx,
  double dy, {
  required List<CanvasRect> others,
  required double tolerance,
  double? grid = CanvasMetrics.grid,
}) {
  final node = start.node(id);
  if (node == null) return (doc: start, guides: const []);
  final movesLeft = corner == 0 || corner == 3, movesTop = corner == 0 || corner == 1;
  var x = (movesLeft ? frame.left : frame.right) + dx;
  var y = (movesTop ? frame.top : frame.bottom) + dy;
  final fixedX = movesLeft ? frame.right : frame.left, fixedY = movesTop ? frame.bottom : frame.top;
  final guides = <CanvasSnapGuide>[];
  if (node.isInk) {
    final scale = math.max(
      0.05,
      math.max((x - fixedX).abs() / math.max(1, frame.width), (y - fixedY).abs() / math.max(1, frame.height)),
    );
    x = fixedX + (movesLeft ? -1 : 1) * frame.width * scale;
    y = fixedY + (movesTop ? -1 : 1) * frame.height * scale;
  } else {
    final sx = CanvasSnap.edge(
      x,
      vertical: true,
      spanStart: math.min(y, fixedY),
      spanEnd: math.max(y, fixedY),
      others: others,
      grid: grid,
      tolerance: tolerance,
    );
    final sy = CanvasSnap.edge(
      y,
      vertical: false,
      spanStart: math.min(x, fixedX),
      spanEnd: math.max(x, fixedX),
      others: others,
      grid: grid,
      tolerance: tolerance,
    );
    x = sx.value;
    y = sy.value;
    guides.addAll([?sx.guide, ?sy.guide]);
    const minimum = CanvasMetrics.minimumCardSize;
    x = movesLeft ? math.min(x, fixedX - minimum.width) : math.max(x, fixedX + minimum.width);
    y = movesTop ? math.min(y, fixedY - minimum.height) : math.max(y, fixedY + minimum.height);
  }
  final next = CanvasRect.fromLTRB(
    math.min(x, fixedX),
    math.min(y, fixedY),
    math.max(x, fixedX),
    math.max(y, fixedY),
  );
  return (doc: start.resize(id, next), guides: guides);
}
