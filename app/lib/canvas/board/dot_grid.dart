import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:duo_ui/duo_ui.dart' show FLucideIcons;
import 'package:flutter/widgets.dart';

import '../../services/device_preferences.dart';
import '../../surface/board_viewport.dart';

/// What an endless canvas shows under everything (the ⚙ › Background, on this device).
enum BoardGrid {
  dots('Dots', FLucideIcons.grip),
  lines('Grid', FLucideIcons.grid3x3),
  none('None', FLucideIcons.square);

  const BoardGrid(this.label, this.icon);
  final String label;
  final IconData icon;

  static BoardGrid of(String? name) => values.asNameMap()[name] ?? dots;

  /// The one chosen on this device.
  static const preference = Preference<BoardGrid>('canvas.grid', _saved, encode: Saved.name);

  static BoardGrid _saved(Object? name) => of(Saved.text(name));
}

/// The board's dots (or with [lines], a grid of thin lines), every [step] canvas points, drawn
/// in screen space each frame (CANVAS.md §3 Viewport). When they close up, every other one
/// fades out between 28 and 14 points apart instead of popping, so a zoom never redraws a
/// different pattern at once.
class DotGrid extends CustomPainter {
  DotGrid(this.viewport, this.color, {this.lines = false}) : super(repaint: viewport);

  final BoardViewport viewport;
  final Color color;
  final bool lines;

  static const step = 20.0;
  static const _closest = 14.0;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = viewport.scale, offset = viewport.offset;
    var spacing = step;
    while (spacing * scale < _closest) {
      spacing *= 2;
    }
    final fade = ((spacing * scale - _closest) / _closest).clamp(0.0, 1.0);
    final world = viewport.visibleWorld(size);
    if (lines) return _lines(canvas, size, world, spacing, fade);
    final strong = <double>[], faint = <double>[];
    final i0 = (world.left / spacing).floor(), i1 = (world.right / spacing).ceil();
    final j0 = (world.top / spacing).floor(), j1 = (world.bottom / spacing).ceil();
    for (var j = j0; j <= j1; j++) {
      final y = j * spacing * scale + offset.dy;
      for (var i = i0; i <= i1; i++) {
        final x = i * spacing * scale + offset.dx;
        (i.isEven && j.isEven ? strong : faint)
          ..add(x)
          ..add(y);
      }
    }
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawRawPoints(ui.PointMode.points, Float32List.fromList(strong), paint);
    if (fade > 0) {
      paint.color = color.withValues(alpha: color.a * fade);
      canvas.drawRawPoints(ui.PointMode.points, Float32List.fromList(faint), paint);
    }
  }

  /// A line every [spacing] points across and down, every other one fading as they close up.
  void _lines(Canvas canvas, Size size, Rect world, double spacing, double fade) {
    final scale = viewport.scale, offset = viewport.offset;
    final strong = Paint()
      ..color = color.withValues(alpha: color.a * 0.5)
      ..strokeWidth = 1;
    final faint = Paint()
      ..color = color.withValues(alpha: color.a * 0.5 * fade)
      ..strokeWidth = 1;
    for (var i = (world.left / spacing).floor(); i <= (world.right / spacing).ceil(); i++) {
      final x = (i * spacing * scale + offset.dx).roundToDouble() + 0.5;
      if (i.isEven || fade > 0) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), i.isEven ? strong : faint);
      }
    }
    for (var j = (world.top / spacing).floor(); j <= (world.bottom / spacing).ceil(); j++) {
      final y = (j * spacing * scale + offset.dy).roundToDouble() + 0.5;
      if (j.isEven || fade > 0) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), j.isEven ? strong : faint);
      }
    }
  }

  @override
  bool shouldRepaint(DotGrid old) => old.viewport != viewport || old.color != color || old.lines != lines;
}
