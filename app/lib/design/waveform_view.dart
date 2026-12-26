import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

/// An audio file's loudness as bars from its start to its end: those already played in
/// [played]'s colour, the rest in [rest]'s (an audio file's page, its card on a board). No [bars] yet, or
/// none on this device: a row of low bars. A tap at a place calls [onSeek] with its fraction of
/// the length.
class WaveformView extends StatelessWidget {
  const WaveformView({
    super.key,
    required this.bars,
    required this.progress,
    required this.played,
    required this.rest,
    this.onSeek,
    this.flatCount = count,
  });

  /// 0–1 each, the loudest 1; null: not read (yet).
  final List<double>? bars;

  /// How much has played, 0–1.
  final double progress;
  final Color played, rest;
  final ValueChanged<double>? onSeek;

  /// How many low bars stand for [bars] that aren't there.
  final int flatCount;

  /// How many bars the page asks for (a card asks for fewer).
  static const count = 96;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => GestureDetector(
      behavior: onSeek == null ? HitTestBehavior.deferToChild : HitTestBehavior.opaque,
      onTapUp: onSeek == null
          ? null
          : (d) => onSeek!((d.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0)),
      child: CustomPaint(
        size: Size(constraints.maxWidth, constraints.maxHeight),
        painter: _WaveformPainter(
          bars ?? List<double>.filled(flatCount, 0),
          progress.clamp(0.0, 1.0),
          played,
          rest,
        ),
      ),
    ),
  );
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter(this.bars, this.progress, this.played, this.rest);

  final List<double> bars;
  final double progress;
  final Color played, rest;

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty || size.isEmpty) return;
    final pitch = size.width / bars.length, width = math.max(1.0, pitch * 0.6);
    final low = math.min(size.height, width); // a silent bar: a dot
    final split = progress * size.width;
    final paint = Paint();
    for (var i = 0; i < bars.length; i++) {
      final x = i * pitch + (pitch - width) / 2;
      final height = math.max(low, bars[i].clamp(0.0, 1.0) * size.height);
      final bar = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, (size.height - height) / 2, width, height),
        Radius.circular(width / 2),
      );
      // A bar the playhead is on is split at it.
      if (x + width <= split) {
        canvas.drawRRect(bar, paint..color = played);
      } else if (x >= split) {
        canvas.drawRRect(bar, paint..color = rest);
      } else {
        canvas.drawRRect(bar, paint..color = rest);
        canvas.save();
        canvas.clipRect(Rect.fromLTRB(x, 0, split, size.height));
        canvas.drawRRect(bar, paint..color = played);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter old) =>
      old.progress != progress || !listEquals(old.bars, bars) || old.played != played || old.rest != rest;
}
