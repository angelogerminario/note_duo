import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../design/design.dart';
import 'ink_paint.dart';
import 'ink_tool.dart' show InkStyle, widthsOf;
import 'live_ink.dart' show inkPath;

/// A short line as [tool] draws it in its [style], on a tile of the pen's panel: with the
/// outline and the paint a stroke really gets (`InkGeometry.outlineOf`, `inkPaint`; the
/// pressure rising and falling along it); for Shapes, the [shape].
class InkSample extends StatelessWidget {
  const InkSample({super.key, required this.tool, required this.style, required this.color, this.shape});

  final InkTool tool;
  final InkStyle style;

  /// [style]'s color on this page (its tool's opacity comes from [inkPaint]).
  final Color color;
  final InkShape? shape;

  static const height = 32.0;

  /// How wide a line of [width] shows: as wide as on the board at 100 % up to half [room], the
  /// rest of the slider's widths squeezed into the other half, so every step is seen.
  static double shownWidth(InkTool tool, double width, double room) {
    final half = room / 2, max = widthsOf(tool).max;
    return width <= half || max <= room ? width : half + half * (width - half) / (max - half);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(painter: _Sample(tool, style.width, color, shape)),
  );
}

class _Sample extends CustomPainter {
  const _Sample(this.tool, this.width, this.color, this.shape);

  final InkTool tool;
  final double width;
  final Color color;
  final InkShape? shape;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = inkPaint(tool, color);
    if (shape case final shape?) {
      final width = InkSample.shownWidth(tool, this.width, 8);
      canvas.drawPath(inkPath(InkGeometry.outlineOf(tool, width, _shape(shape, size, width))), paint);
      return;
    }
    final marker = tool == InkTool.marker;
    final width = InkSample.shownWidth(tool, this.width, marker ? size.height : 14);
    const n = 48;
    final pad = 6 + width / 2;
    // The highlighter runs straight, as over a line of text.
    final amp = marker ? 0.0 : ((size.height - width) / 2 - 2).clamp(0.0, 9.0);
    final points = Float64List(3 * (n + 1));
    for (var i = 0; i <= n; i++) {
      final t = i / n;
      points
        ..[3 * i] = pad + (size.width - 2 * pad) * t
        ..[3 * i + 1] = size.height / 2 + amp * math.cos(t * 3 * math.pi)
        ..[3 * i + 2] = 0.3 + 0.5 * math.sin(t * math.pi);
    }
    canvas.drawPath(inkPath(InkGeometry.outlineOf(tool, width, points)), paint);
  }

  /// [shape] in the middle of [size]: a line or an arrow rising across it, an outline in a box
  /// a little wider than it is tall.
  Float64List _shape(InkShape shape, Size size, double width) {
    final inset = width / 2 + 5, mid = size.width / 2, h = size.height - 2 * inset;
    final half = switch (shape) {
      InkShape.line || InkShape.arrow => h * 0.9,
      _ => h * 0.7,
    };
    final low = CanvasPoint(mid - half, size.height - inset), high = CanvasPoint(mid + half, inset);
    return switch (shape) {
      InkShape.line || InkShape.arrow => shapePoints(shape, low, high, width: width),
      _ => shapePoints(
        shape,
        CanvasPoint(mid - half, inset),
        CanvasPoint(mid + half, size.height - inset),
        width: width,
      ),
    };
  }

  @override
  bool shouldRepaint(_Sample old) =>
      old.tool != tool || old.color != color || old.width != width || old.shape != shape;
}

/// One of a tool's kinds to pick in its panel (a pen's type, a shape): its [sample] over its
/// [name], the one [picked] outlined and tinted.
class InkKindTile extends StatelessWidget {
  const InkKindTile({
    super.key,
    required this.sample,
    required this.name,
    required this.label,
    required this.picked,
    required this.onPress,
  });

  final Widget sample;

  /// The name under it, [label] what VoiceOver reads ("Fountain", "Fountain Pen").
  final String name, label;
  final bool picked;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors, text = context.text;
    return FTappable(
      semanticsLabel: label,
      selected: picked,
      semanticsInMutuallyExclusiveGroup: true,
      onPress: onPress,
      child: AnimatedContainer(
        duration: context.motion(Motion.light),
        padding: const EdgeInsets.fromLTRB(2, 7, 2, 5),
        decoration: BoxDecoration(
          color: picked
              ? context.tokens.wash(colors.primary, strong: true)
              : colors.muted,
          borderRadius: ToolbarMetrics.buttonRadius(context),
          border: Border.all(color: picked ? colors.primary : colors.primary.withValues(alpha: 0), width: 2),
        ),
        child: ExcludeSemantics(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 3,
            children: [
              sample,
              // The tiles keep one height: a long name (large text) shrinks into its line.
              SizedBox(
                height: 16,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    name,
                    maxLines: 1,
                    style: (picked ? text.xs.medium : text.xs).copyWith(
                      fontSize: 11.5,
                      color: picked ? colors.foreground : colors.mutedForeground,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
