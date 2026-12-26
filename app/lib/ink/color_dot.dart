import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../design/design.dart';
import 'canvas_palette.dart';

/// A canvas color as a dot of [size]. No color is a ring in the dim line color, or for ink
/// ([inks]) a dot in the text color, which it is drawn in.
class ColorDot extends StatelessWidget {
  const ColorDot(this.color, {super.key, this.palette, this.inks = false, this.size = 18});

  final CanvasColor? color;
  final CanvasPalette? palette;
  final bool inks;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = palette ?? CanvasPalette.of(context);
    final fill = inks ? p.ink(color) : p.color(color);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill,
        border: fill == null ? Border.all(color: p.dim, width: 1.5) : null,
      ),
    );
  }
}

/// An ink color to pick in the pen's panel: its dot, and once [picked] a ring in the text color
/// a little off it (no key behind it: a fill would sit under the color it says).
class InkColorButton extends StatelessWidget {
  const InkColorButton(
    this.color, {
    super.key,
    required this.palette,
    required this.label,
    required this.picked,
    required this.onPress,
  });

  final CanvasColor? color;
  final CanvasPalette palette;
  final String label;
  final bool picked;
  final VoidCallback onPress;

  static const _dot = 22.0, _gap = 3.0, _ring = 2.5;

  @override
  Widget build(BuildContext context) => toolbarTip(
    label,
    FTappable(
      semanticsLabel: label,
      selected: picked,
      semanticsInMutuallyExclusiveGroup: true,
      onPress: onPress,
      child: SizedBox.square(
        dimension: ToolbarMetrics.buttonHeight,
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedScale(
              scale: picked ? 1 : 0.7,
              duration: context.motion(Motion.light),
              curve: Curves.easeOut,
              child: AnimatedOpacity(
                opacity: picked ? 1 : 0,
                duration: context.motion(Motion.light),
                child: Container(
                  width: _dot + 2 * (_gap + _ring),
                  height: _dot + 2 * (_gap + _ring),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: context.theme.colors.foreground, width: _ring),
                  ),
                ),
              ),
            ),
            ColorDot(color, palette: palette, inks: true, size: _dot),
          ],
        ),
      ),
    ),
  );
}
