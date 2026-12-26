import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../ink/canvas_palette.dart';
import '../../surface/board_viewport.dart';
import '../cards/card_strip.dart' show StripGeometry;
import '../cards/outline_pieces.dart';
import '../document/canvas_document.dart';
import 'board_drags.dart';
import 'board_pulls.dart';
import 'board_selection.dart';

/// What the selection looks like, in screen space (constant widths at any zoom): a ring in
/// the accent color around each selected node, selected arrows drawn over in it, the corner
/// handles of the one selected node, its side dots (arrows are pulled from them), the ends of
/// the one selected arrow, an arrow being pulled and the card it would connect to, the
/// selection rectangle and a move's snapping guides.
class SelectionPainter extends CustomPainter {
  SelectionPainter({
    required this.viewport,
    required this.board,
    required this.document,
    required this.palette,
  }) : super(repaint: Listenable.merge([viewport, board, board.overflow, document]));

  final BoardViewport viewport;
  final BoardState board;
  final CanvasDocument document;
  final CanvasPalette palette;

  static const handleSize = 11.0, dotSize = 12.0;

  Offset _screen(CanvasPoint p) => viewport.toScreen(Offset(p.x, p.y));

  Rect _rect(CanvasRect r) => Rect.fromPoints(_screen(r.origin), _screen(CanvasPoint(r.right, r.bottom)));

  @override
  void paint(Canvas canvas, Size size) {
    final doc = document.doc;
    if (doc == null) return;
    final accent = palette.accent;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = accent;
    final selection = board.selection;
    final pull = board.pull;
    for (final id in selection.edges) {
      final edge = doc.edge(id);
      final route = edge == null ? null : doc.routeFor(edge);
      if (route == null) continue;
      final a = _screen(route.start),
          b = _screen(route.control1),
          c = _screen(route.control2),
          d = _screen(route.end);
      canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..cubicTo(b.dx, b.dy, c.dx, c.dy, d.dx, d.dy),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..color = accent,
      );
    }
    final fill = Paint()..color = palette.card;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = accent;
    final boxes = [
      for (final id in selection.nodes)
        if (doc.node(id) case final node?)
          board.overflow.isOpen(id)
              ? board.overflow.frameOf(node)
              : StripGeometry.drawn(node, viewport.scale),
      for (final ref in selection.strokes) ?doc.strokeBoundsOf([ref]),
    ];
    for (final box in boxes) {
      // In pieces: a live web card's page keeps its pointer on macOS (internal 1159).
      drawOutlinePieces(canvas, RRect.fromRectAndRadius(_rect(box).inflate(3), palette.corner(6)), line);
    }
    final single = selection.singleBox(doc, viewport.scale);
    if (single != null && document.canEdit && board.editing == null && pull == null && !board.openAlone) {
      for (final corner in cornersOf(single)) {
        final r = Rect.fromCenter(center: _screen(corner), width: handleSize, height: handleSize);
        canvas
          ..drawRect(r, fill)
          ..drawRect(r, ring);
      }
    }
    if (pull == null && document.canEdit) {
      if (connectableNode(doc, board) case final node?) {
        final dot = Paint()..color = accent;
        for (final p in dotsOf(StripGeometry.drawn(node, viewport.scale), dotOffset / viewport.scale)) {
          canvas
            ..drawCircle(_screen(p), dotSize / 2, dot)
            ..drawCircle(
              _screen(p),
              dotSize / 2,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2
                ..color = palette.card,
            );
        }
      }
      if (selection.count == 1 && selection.edges.length == 1 && board.labelEditing == null) {
        if (endsOf(doc, selection.edges.single) case (final a, final b)) {
          for (final p in [a, b]) {
            canvas
              ..drawCircle(_screen(p), handleSize / 2, fill)
              ..drawCircle(_screen(p), handleSize / 2, ring);
          }
        }
      }
    }
    if (pull != null) {
      if (pull.target case (:final node, side: _)) {
        if (doc.node(node) case final target?) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              _rect(StripGeometry.drawn(target, viewport.scale)).inflate(3),
              palette.corner(6),
            ),
            line,
          );
        }
      }
      if (pullRoute(doc, pull) case final route?) {
        final a = _screen(route.start), b = _screen(route.control1), c = _screen(route.control2);
        final d = _screen(route.end);
        canvas.drawPath(
          Path()
            ..moveTo(a.dx, a.dy)
            ..cubicTo(b.dx, b.dy, c.dx, c.dy, d.dx, d.dy),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round
            ..color = accent,
        );
        canvas.drawCircle(d, 4, Paint()..color = accent);
      }
    }
    if (board.marquee case final m?) {
      final r = _rect(m);
      canvas
        ..drawRect(r, Paint()..color = accent.withValues(alpha: 0.08))
        ..drawRect(r, line..strokeWidth = 1);
    }
    if (board.lasso case final lasso? when lasso.length > 1) {
      final path = Path()..addPolygon([for (final p in lasso) _screen(p)], false);
      canvas
        ..drawPath(path, Paint()..color = accent.withValues(alpha: 0.08))
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..strokeJoin = StrokeJoin.round
            ..color = accent,
        );
    }
    final guide = Paint()
      ..strokeWidth = 1
      ..color = accent;
    for (final g in board.guides) {
      final (a, b) = g.isVertical
          ? (CanvasPoint(g.position, g.from), CanvasPoint(g.position, g.to))
          : (CanvasPoint(g.from, g.position), CanvasPoint(g.to, g.position));
      canvas.drawLine(_screen(a), _screen(b), guide);
    }
  }

  @override
  bool shouldRepaint(SelectionPainter old) =>
      old.viewport != viewport || old.board != board || old.document != document || old.palette != palette;
}
