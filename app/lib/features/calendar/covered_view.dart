import 'dart:math' as math;

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';

/// The view under the calendar as the month opens over it ([t]): it stays, darkening and
/// stepping back (a little smaller from its top, its corners rounding) over a darker ground,
/// as a page under a sheet. It has the page's own background, so the ground never shows through
/// it. Still, it's as it is (and takes taps).
class CoveredView extends StatelessWidget {
  const CoveredView({super.key, required this.t, required this.child});

  final double t;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // The ground, always darker than the page on it; half black would be a heavy slab in a light
    // theme.
    final dark = context.theme.colors.brightness == Brightness.dark ? 0.5 : 0.32;
    final colors = context.theme.colors, black = const Color(0xff000000);
    // The same tree at any t (the view keeps its state, its scroll).
    return ColoredBox(
      color: Color.lerp(colors.background, black, dark * t)!,
      child: IgnorePointer(
        ignoring: t > 0,
        child: Transform.scale(
          scale: 1 - 0.07 * t,
          alignment: Alignment.topCenter,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18 * math.min(1, t * 3)),
            clipBehavior: t > 0 ? Clip.antiAlias : Clip.none,
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                RepaintBoundary(
                  child: ColoredBox(color: colors.background, child: child),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: ColoredBox(color: black.withValues(alpha: 0.24 * t)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
