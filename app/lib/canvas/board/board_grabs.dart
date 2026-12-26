import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../surface/board_viewport.dart';
import '../cards/card_strip.dart';
import 'board_drags.dart';
import 'board_pulls.dart';
import 'board_selection.dart';
import 'far_layer.dart';

// What is under a pointer on the board, besides cards and arrows (`CanvasQueries.hit`): the
// handles drawn in screen space, grabbed within a finger's (24) or a pointer's (12) reach.

double _grab(bool precise) => precise ? 12 : 24;

bool _near(BoardViewport v, CanvasPoint p, Offset local, bool precise) =>
    (v.toScreen(Offset(p.x, p.y)) - local).distance <= _grab(precise);

/// The corner handle of the one selected node or stroke under [local] (0 top-left, clockwise).
int? cornerAt(CanvasDoc? doc, BoardState board, BoardViewport v, Offset local, {required bool precise}) {
  if (board.editing != null || board.openAlone || doc == null) return null;
  final box = board.selection.singleBox(doc, v.scale);
  if (box == null) return null;
  final corners = cornersOf(box);
  for (var i = 0; i < corners.length; i++) {
    if (_near(v, corners[i], local, precise)) return i;
  }
  return null;
}

/// A side dot of the connectable node, or an end of the one selected arrow, under [local].
PullSource? pullAt(CanvasDoc? doc, BoardState board, BoardViewport v, Offset local, {required bool precise}) {
  if (doc == null) return null;
  if (connectableNode(doc, board) case final node?) {
    final dots = dotsOf(StripGeometry.drawn(node, v.scale), dotOffset / v.scale);
    for (var i = 0; i < dots.length; i++) {
      if (_near(v, dots[i], local, precise)) return NewArrow(node.id, CanvasSide.values[i]);
    }
  }
  final s = board.selection;
  if (s.count == 1 && s.edges.length == 1 && board.labelEditing == null) {
    if (endsOf(doc, s.edges.single) case (final start, final end)) {
      if (_near(v, end, local, precise)) return ArrowEnd(s.edges.single, atStart: false);
      if (_near(v, start, local, precise)) return ArrowEnd(s.edges.single, atStart: true);
    }
  }
  return null;
}

/// The card or group under a mouse at [local], or just outside it by its dots (they show).
String? hoveredAt(CanvasDoc? doc, BoardViewport v, Offset local) {
  final w = v.toWorld(local);
  final node = doc?.connectable(CanvasPoint(w.dx, w.dy), margin: (dotOffset + 12) / v.scale);
  return node == null || node.isInk ? null : node.id;
}

/// Where a label is typed, on the screen: centered on an arrow's middle, or over a group's
/// title strip.
Rect? labelFieldRect(CanvasDoc doc, LabelTarget target, BoardViewport v) {
  if (target.group) {
    final frame = doc.node(target.id)?.frame;
    if (frame == null) return null;
    final corner = v.toScreen(Offset(frame.left, frame.top));
    final width = (frame.width * v.scale).clamp(180.0, 320.0);
    final strip = StripGeometry.of(frame, v.scale) * v.scale; // its height on the screen
    return Rect.fromLTWH(corner.dx, corner.dy - strip / 2 - 20, width, 40);
  }
  final e = doc.edge(target.id);
  final route = e == null ? null : doc.routeFor(e);
  if (route == null) return null;
  final m = route.middle;
  return Rect.fromCenter(center: v.toScreen(Offset(m.x, m.y)), width: 220, height: 40);
}

/// The card whose title strip's ↗ ([StripGeometry.openButton]) [at] is on, when [hit] is
/// that card; a finger gets 8 more points around it, inside the card.
String? openButtonAt(CanvasDoc? doc, CanvasHit? hit, CanvasPoint at, double scale, bool precise) {
  final node = hit is NodeHit ? doc?.node(hit.id) : null;
  final b = node == null || FarView.isName(node, scale) ? null : StripGeometry.openButton(node, scale);
  if (b == null) return null;
  final m = precise ? 0 : 8 / scale;
  return CanvasRect(b.left - m, b.top, b.width + m, b.height + m).contains(at) ? node!.id : null;
}

/// Two taps on the same thing (a double tap).
bool sameTarget(CanvasHit? a, CanvasHit? b) => switch ((a, b)) {
  (null, null) => true,
  (NodeHit(id: final x), NodeHit(id: final y)) || (EdgeHit(id: final x), EdgeHit(id: final y)) => x == y,
  _ => false,
};
