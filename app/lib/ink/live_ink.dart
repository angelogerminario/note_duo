import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:json_canvas/json_canvas.dart';

import 'ink_paint.dart';
import 'ink_viewport.dart';

/// A growable list of `x, y, pressure` triples: the stroke being drawn.
class PointBuffer {
  Float64List _data = Float64List(3 * 256);
  int _length = 0;

  int get length => _length ~/ 3;
  bool get isEmpty => _length == 0;
  double pressure(int i) => _data[3 * i + 2];

  void add(double x, double y, double pressure) {
    if (_length + 3 > _data.length) {
      _data = Float64List(_data.length * 2)..setRange(0, _length, _data);
    }
    _data[_length++] = x;
    _data[_length++] = y;
    _data[_length++] = pressure;
  }

  void clear() => _length = 0;

  /// All the points at once (a shape being dragged out, a straightened stroke).
  void replace(Float64List points) {
    clear();
    for (var i = 0; i + 2 < points.length; i += 3) {
      add(points[i], points[i + 1], points[i + 2]);
    }
  }

  Float64List toList() => Float64List.fromList(Float64List.sublistView(_data, 0, _length));
}

/// The stroke being drawn (canvas points), its predicted tail and the eraser's place.
class LiveInk extends ChangeNotifier {
  final points = PointBuffer();

  /// `x, y, pressure` triples ahead of the last real sample; replaced on every input.
  Float64List predicted = Float64List(0);
  bool active = false;
  InkTool tool = InkTool.pen;
  Color color = const Color(0xFF000000);
  double width = 3;

  /// The eraser's place on the screen while it is down.
  Offset? eraser;

  void begin(InkTool tool, Color color, double width) {
    points.clear();
    predicted = Float64List(0);
    this.tool = tool;
    this.color = color;
    this.width = width;
    active = true;
  }

  void end() {
    active = false;
    points.clear();
    predicted = Float64List(0);
    eraser = null;
    notifyListeners();
  }

  void changed() => notifyListeners();
}

/// [outline] as a path (non-zero fill).
Path inkPath(InkOutline outline) {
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

/// The stroke being drawn, in screen space over the board: the same outline the drawn stroke
/// gets (`InkGeometry.outlineOf`), so lifting changes nothing; the predicted tail faint, its own
/// shape from the last real point on, so a wrong guess never bends real ink; the eraser's ring.
class LivePainter extends CustomPainter {
  LivePainter({required this.live, required this.viewport, required this.ring, this.clip})
    : super(repaint: Listenable.merge([live, viewport]));

  final LiveInk live;
  final InkViewport viewport;

  /// The eraser ring's color.
  final Color ring;

  /// Where the stroke shows, in canvas points (a paper canvas's pages); null: anywhere.
  final Path? Function()? clip;

  /// The eraser's radius on the screen.
  static const eraserRadius = 12.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (live.eraser case final at?) {
      canvas.drawCircle(
        at,
        eraserRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = ring,
      );
    }
    if (!live.active || live.points.isEmpty) return;
    final real = live.points.toList(), n = live.points.length;
    canvas
      ..save()
      ..translate(viewport.offset.dx, viewport.offset.dy)
      ..scale(viewport.scale);
    if (clip?.call() case final pages?) canvas.clipPath(pages);
    canvas.drawPath(_shape(real), inkPaint(live.tool, live.color));
    if (live.predicted.isNotEmpty) {
      final tail = Float64List(3 + live.predicted.length)
        ..setRange(0, 3, real, 3 * (n - 1))
        ..setRange(3, 3 + live.predicted.length, live.predicted);
      canvas.drawPath(_shape(tail), inkPaint(live.tool, live.color, strength: 0.5));
    }
    canvas.restore();
  }

  Path _shape(Float64List points) => inkPath(InkGeometry.outlineOf(live.tool, live.width, points));

  @override
  bool shouldRepaint(LivePainter old) =>
      old.ring != ring || old.clip != clip;
}
