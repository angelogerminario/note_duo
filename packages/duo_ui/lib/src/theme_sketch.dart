import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:theme_files/theme_files.dart';

import 'theme_fonts.dart';
import 'tokens.dart';

/// The colours of a theme shown in [brightness].
ThemeBrightness themeBrightness(Brightness brightness) =>
    brightness == Brightness.dark ? ThemeBrightness.dark : ThemeBrightness.light;

/// A theme in small, drawn by one painter: its frame and page, "Aa" in its note font, lines of text,
/// a link and a checked box in its accent. [doc] is the whole theme (`resolveTheme`).
class ThemeSketch extends StatelessWidget {
  const ThemeSketch(this.doc, this.brightness, {super.key});

  final ThemeDoc doc;
  final Brightness brightness;

  /// Its width over its height.
  static const aspectRatio = 1.36;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: aspectRatio,
    child: CustomPaint(painter: _SketchPainter(doc, brightness)),
  );
}

class _SketchPainter extends CustomPainter {
  const _SketchPainter(this.doc, this.brightness);

  final ThemeDoc doc;
  final Brightness brightness;

  @override
  void paint(Canvas canvas, Size size) {
    final colors = doc.colors(themeBrightness(brightness));
    Paint of(String key, [double alpha = 1]) {
      final color = Color(colors[key]!);
      return Paint()..color = color.withValues(alpha: color.a * alpha);
    }

    // Drawn on a page 100 wide.
    final unit = size.width / 100, height = 100 / ThemeSketch.aspectRatio;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(unit)
      ..drawRect(Rect.fromLTWH(0, 0, 100, height), of('background'))
      ..drawRect(Rect.fromLTWH(0, 0, 26, height), of('sidebar'))
      ..drawRect(Rect.fromLTWH(26, 0, 0.8, height), of('sidebarBorder'));
    void line(double x, double y, double width, Paint paint) => canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, width, 3), const Radius.circular(1.5)),
      paint,
    );
    final letters = TextPainter(
      text: TextSpan(
        text: 'Aa',
        style: TextStyle(
          fontFamily: fontFamily(doc.fontsIn(themeBrightness(brightness)).note, DefaultFonts.sans),
          fontSize: 17,
          height: 1,
          fontWeight: FontWeight.w600,
          color: Color(colors['foreground']!),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    letters.paint(canvas, const Offset(35, 8));
    letters.dispose();
    final words = of('foreground', 0.4);
    line(35, 32, 55, words);
    line(35, 40, 31, of('link'));
    final corner = Radius.circular((2.4 * (doc.radius ?? 1)).clamp(0, 4.5));
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(35, 48, 9, 9), corner), of('primary'));
    line(49, 51, 41, words);
    line(35, 62, 50, words);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SketchPainter old) => old.doc != doc || old.brightness != brightness;
}

/// A theme's frame, page, text and accent side by side, by day and by night.
class ThemeSwatches extends StatelessWidget {
  const ThemeSwatches(this.doc, {super.key});

  final ThemeDoc doc;

  static const _shown = ['sidebar', 'background', 'foreground', 'primary'];

  @override
  Widget build(BuildContext context) {
    final theme = context.theme, scaling = context.tokens.scaling;
    final corners = BorderRadius.all(context.tokens.corner(5));
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        for (final mode in ThemeBrightness.values)
          DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: corners,
              border: Border.all(color: theme.colors.border, width: math.max(1, theme.style.borderWidth)),
            ),
            child: ClipRRect(
              borderRadius: corners,
              child: Row(
                children: [
                  for (final key in _shown)
                    SizedBox(
                      width: 11 * scaling,
                      height: 18 * scaling,
                      child: ColoredBox(color: Color(doc.colors(mode)[key]!)),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
