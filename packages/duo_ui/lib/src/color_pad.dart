import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'tokens.dart';

// A color picked by hand: our own on forui's colors rather than a package's (the pub.dev
// pickers are Material widgets).

/// `#RRGGBB` of [color], its alpha dropped.
String hexOf(Color color) =>
    '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0')}';

/// The `0xRRGGBB` [text] spells (`#` optional; six digits, or three as `#RGB`), or null.
int? parseHex(String text) {
  var digits = text.trim();
  if (digits.startsWith('#')) digits = digits.substring(1);
  if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(digits)) return null;
  if (digits.length == 3) digits = [for (final d in digits.split('')) '$d$d'].join();
  return digits.length == 6 ? int.parse(digits, radix: 16) : null;
}

/// A square of shades (saturation across, brightness up) over a bar of hues, each with a
/// ring at the current color; a touch or a drag picks. [onChanged] on every move, [onEnd]
/// when the finger lifts. The color is HSV so a grey keeps its hue.
class ColorPad extends StatelessWidget {
  const ColorPad({super.key, required this.color, required this.onChanged, this.onEnd, this.height = 140});

  final HSVColor color;
  final ValueChanged<HSVColor> onChanged;
  final VoidCallback? onEnd;

  /// The square's height; the hue bar is [barHeight] under it.
  final double height;

  static const barHeight = 24.0;

  @override
  Widget build(BuildContext context) {
    final c = color;
    String percent(double v) => '${(v * 100).round()} %';
    String shade(HSVColor c) => '${percent(c.saturation)} saturation, ${percent(c.value)} brightness';
    String hue(HSVColor c) => '${c.hue.round()}°';
    final (brighter, darker) = (
      c.withValue((c.value + 0.05).clamp(0, 1)),
      c.withValue((c.value - 0.05).clamp(0, 1)),
    );
    final (later, earlier) = (c.withHue((c.hue + 10) % 360), c.withHue((c.hue + 350) % 360));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: height,
          child: _Area(
            key: const Key('color-pad-shades'),
            painter: _Shades(c.hue),
            at: Offset(c.saturation, 1 - c.value),
            ring: c.toColor(),
            onPick: (p) => onChanged(c.withSaturation(p.dx).withValue(1 - p.dy)),
            onEnd: onEnd,
            label: 'Shade',
            value: (shade(c), up: shade(brighter), down: shade(darker)),
            step: (up) => onChanged(up ? brighter : darker),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: barHeight,
          child: _Area(
            key: const Key('color-pad-hues'),
            painter: const _Hues(),
            at: Offset(c.hue / 360, 0.5),
            ring: HSVColor.fromAHSV(1, c.hue, 1, 1).toColor(),
            onPick: (p) => onChanged(c.withHue((p.dx * 360).clamp(0, 359.9))),
            onEnd: onEnd,
            label: 'Hue',
            value: (hue(c), up: hue(later), down: hue(earlier)),
            step: (up) => onChanged(up ? later : earlier),
          ),
        ),
      ],
    );
  }
}

/// One of the pad's two areas: its painting clipped round, a ring at [at] (0…1 both ways),
/// and the touch that moves it.
class _Area extends StatelessWidget {
  const _Area({
    super.key,
    required this.painter,
    required this.at,
    required this.ring,
    required this.onPick,
    required this.onEnd,
    required this.label,
    required this.value,
    required this.step,
  });

  final CustomPainter painter;
  final Offset at;
  final Color ring;
  final ValueChanged<Offset> onPick;
  final VoidCallback? onEnd;
  final String label;

  /// What VoiceOver reads now, and after a swipe up or down ([step]).
  final (String, {String up, String down}) value;
  final void Function(bool up) step;

  static const _ring = 22.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      void pick(Offset local) =>
          onPick(Offset((local.dx / size.width).clamp(0, 1), (local.dy / size.height).clamp(0, 1)));
      final colors = context.theme.colors;
      return Semantics(
        label: label,
        value: value.$1,
        increasedValue: value.up,
        decreasedValue: value.down,
        onIncrease: () => step(true),
        onDecrease: () => step(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: (d) => pick(d.localPosition),
          onPanUpdate: (d) => pick(d.localPosition),
          onPanEnd: (_) => onEnd?.call(),
          // A touch that doesn't move: picked on the way down, ended here.
          onPanCancel: () => onEnd?.call(),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: ShapeDecoration(
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.all(context.tokens.cornerAt(10)),
                      side: BorderSide(color: colors.border),
                    ),
                  ),
                  child: ClipRSuperellipse(
                    borderRadius: BorderRadius.all(context.tokens.cornerAt(10)),
                    child: CustomPaint(painter: painter),
                  ),
                ),
              ),
              Positioned(
                left: at.dx * size.width - _ring / 2,
                top: at.dy * size.height - _ring / 2,
                child: IgnorePointer(
                  child: Container(
                    width: _ring,
                    height: _ring,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: ring,
                      border: Border.all(color: const Color(0xFFFFFFFF), width: 3),
                      boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 4)],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// White to the pure hue across, darkening to black downwards.
class _Shades extends CustomPainter {
  const _Shades(this.hue);

  final double hue;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas
      ..drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            colors: [const Color(0xFFFFFFFF), HSVColor.fromAHSV(1, hue, 1, 1).toColor()],
          ).createShader(rect),
      )
      ..drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00000000), Color(0xFF000000)],
          ).createShader(rect),
      );
  }

  @override
  bool shouldRepaint(_Shades old) => old.hue != hue;
}

/// The hues, red to red.
class _Hues extends CustomPainter {
  const _Hues();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: [for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, h % 360, 1, 1).toColor()],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_Hues old) => false;
}
