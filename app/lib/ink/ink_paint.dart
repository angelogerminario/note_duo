import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:json_canvas/json_canvas.dart';

import 'ink_tool.dart';

// How a stroke's outline is filled (CANVAS.md §2 "Pen types"): its color at its tool's
// opacity, the pencil's through a grain of graphite.

/// A grain tile: white specks of uneven strength, drawn once (64 × 64 pixels, the same every
/// run).
final ui.Image _grain = () {
  const size = 64;
  final random = math.Random(7);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final paint = Paint();
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final strength = 0.35 + 0.65 * math.pow(random.nextDouble(), 0.55);
      paint.color = Color.fromRGBO(255, 255, 255, strength);
      canvas.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1), paint);
    }
  }
  return recorder.endRecording().toImageSync(size, size);
}();

/// A grain's speck, in canvas points: fine at 100 %, coarser zoomed in, as paper's tooth.
const _speck = 0.4;

/// The grain over the canvas, made once (the ink's color comes from each paint's filter).
final _shader = ImageShader(
  _grain,
  TileMode.repeated,
  TileMode.repeated,
  Float64List.fromList([_speck, 0, 0, 0, 0, _speck, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
);

/// The paint for [tool]'s ink in [color] (its own alpha kept), [strength] times as opaque.
Paint inkPaint(InkTool tool, Color color, {double strength = 1}) {
  final ink = color.withValues(alpha: color.a * inkOpacity(tool) * strength);
  if (tool != InkTool.pencil) return Paint()..color = ink;
  return Paint()
    ..shader = _shader
    // The grain's strength as the ink's alpha, the ink's color.
    ..colorFilter = ColorFilter.mode(ink, BlendMode.srcIn);
}
