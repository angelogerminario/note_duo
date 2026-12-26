import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../ink/canvas_palette.dart';
import '../../ink/ink_paint.dart';
import '../recording/canvas_recordings.dart';

/// The drawings, in canvas points: each stroke's filled outline (`InkGeometry.outline`), placed by
/// its drawing's frame (moved or resized in Obsidian too). Outlines are built once per drawing and
/// scale, around the canvas origin, and painted moved to the drawing's place: dragging a drawing
/// doesn't rebuild them. While a recording plays ([playback]), its strokes are drawn at their
/// strength ([CanvasRecordings.strength]), repainted each frame.
class InkLayer extends CustomPainter {
  InkLayer({required this.drawings, required this.palette, this.playback}) : super(repaint: playback?.frames);

  final List<CanvasNode> drawings;
  final CanvasPalette palette;
  final CanvasRecordings? playback;

  static final _outlines = Expando<(double, double, List<(InkStroke, Path)>)>();

  static List<(InkStroke, Path)> _of(InkDrawing drawing, InkPlacement placement) {
    if (_outlines[drawing] case (
      final sx,
      final sy,
      final paths,
    ) when sx == placement.scaleX && sy == placement.scaleY) {
      return paths;
    }
    final around = InkPlacement(
      scaleX: placement.scaleX,
      scaleY: placement.scaleY,
      reference: placement.reference,
      origin: const CanvasPoint(0, 0),
    );
    final paths = [
      for (final stroke in drawing.strokes)
        (stroke, _path(InkGeometry.outline(around.strokeToCanvas(stroke)))),
    ];
    _outlines[drawing] = (placement.scaleX, placement.scaleY, paths);
    return paths;
  }

  static Path _path(InkOutline outline) {
    final path = Path();
    for (final Float64List p in outline.polygons) {
      if (p.length < 6) continue;
      path.moveTo(p[0], p[1]);
      for (var i = 2; i < p.length; i += 2) {
        path.lineTo(p[i], p[i + 1]);
      }
      path.close();
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final node in drawings) {
      final drawing = node.ink!, placement = drawing.placement(node.frame);
      canvas
        ..save()
        ..translate(placement.origin.x, placement.origin.y);
      for (final (stroke, path) in _of(drawing, placement)) {
        final strength = playback?.strength(stroke.recorded) ?? 1;
        canvas.drawPath(path, inkPaint(stroke.tool, palette.ink(stroke.color), strength: strength));
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(InkLayer old) =>
      old.palette != palette || old.playback != playback || !_same(old.drawings, drawings);

  static bool _same(List<CanvasNode> a, List<CanvasNode> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }
}
