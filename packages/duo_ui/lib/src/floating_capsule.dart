import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'surface_theme.dart';
import 'tokens.dart';

/// A bar floating over the page: the page's own colour and a hairline, in a capsule as round as it
/// is short (a circle when square) with the theme's default corners, squarer with smaller ones
/// ([DuoTokens.capsule]), a soft shadow under it. The screens' bar's (`FloatingNavBar`). [raised]:
/// the phone bar's deeper shadow. Never see-through: the app has no blur (internal 1617).
class FloatingCapsule extends StatelessWidget {
  const FloatingCapsule({super.key, required this.child, this.raised = false});

  final Widget child;
  final bool raised;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final dark = colors.brightness == Brightness.dark;
    const black = Color(0xff000000);
    final shadows = raised
        ? [
            BoxShadow(
              color: black.withValues(alpha: dark ? 0.4 : 0.14),
              blurRadius: 30,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: black.withValues(alpha: dark ? 0.2 : 0.08),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
          ]
        : [
            BoxShadow(
              color: black.withValues(alpha: dark ? 0.3 : 0.1),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final radius = BorderRadius.all(
          context.tokens.capsule(math.min(constraints.maxWidth, constraints.maxHeight)),
        );
        return DecoratedBox(
          decoration: ShapeDecoration(
            shape: RoundedSuperellipseBorder(borderRadius: radius),
            shadows: shadows,
          ),
          child: ClipRSuperellipse(
            borderRadius: radius,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: context.tokens.ui.popover,
                shape: RoundedSuperellipseBorder(
                  borderRadius: radius,
                  side: BorderSide(color: colors.foreground.withValues(alpha: dark ? 0.14 : 0.08)),
                ),
              ),
              child: SizedBox.expand(child: SurfaceTheme(ThemeSurface.page, child: child)),
            ),
          ),
        );
      },
    );
  }
}
