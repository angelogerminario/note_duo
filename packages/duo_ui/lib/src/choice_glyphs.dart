import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

// What a few steps are drawn as in a `SegmentChoice`: a corner, lines of text.

/// The top left corner of a box rounded by [radius] points: a step of Corners.
class CornerGlyph extends StatelessWidget {
  const CornerGlyph(this.radius, {super.key});

  final double radius;

  static const _side = 16.0;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(_side),
    painter: _CornerPainter(
      radius,
      DefaultTextStyle.of(context).style.color ?? context.theme.colors.foreground,
    ),
  );
}

class _CornerPainter extends CustomPainter {
  const _CornerPainter(this.radius, this.color);

  final double radius;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = radius.clamp(0.0, size.width - 1);
    canvas.drawPath(
      Path()
        ..moveTo(1, size.height)
        ..lineTo(1, 1 + r)
        ..arcToPoint(Offset(1 + r, 1), radius: Radius.circular(r))
        ..lineTo(size.width, 1),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = r == 0 ? StrokeJoin.miter : StrokeJoin.round
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_CornerPainter old) => radius != old.radius || color != old.color;
}

/// Three lines of text [spacing] apart (times their height): a step of Line Spacing.
class LinesGlyph extends StatelessWidget {
  const LinesGlyph(this.spacing, {super.key});

  final double spacing;

  @override
  Widget build(BuildContext context) {
    final color = DefaultTextStyle.of(context).style.color ?? context.theme.colors.foreground;
    final gap = ((spacing - 1) * 7).clamp(1.0, 7.0);
    return SizedBox(
      width: 16,
      height: 20,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: gap,
        children: [
          for (final width in const [16.0, 16.0, 10.0])
            DecoratedBox(
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(1)),
              child: SizedBox(width: width, height: 2),
            ),
        ],
      ),
    );
  }
}
