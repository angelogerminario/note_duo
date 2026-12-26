import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:theme_files/theme_files.dart' show contrastOf;

import 'motion.dart';
import 'tokens.dart';

/// The grip on a column's resizable line (the sidebar's, the inspector's): a capsule on the line,
/// iPadOS's split view handle's shape, ringed in the page's colour with a soft shadow. While a
/// pointer is on the line or a drag holds it ([active]) it grows longer and wider and darkens.
/// What drags is [hitSizeOf], more than it draws; the shell draws it over its own line (forui's
/// `FResizable` has no folding away), and it takes no pointer itself.
class ResizeThumb extends StatelessWidget {
  const ResizeThumb({super.key, this.active = false});

  final bool active;

  /// The capsule at rest and engaged, and the area that drags (unscaled).
  static const _rest = Size(7, 48), _engaged = Size(9, 68), _hit = Size(16, 84);

  /// The area a drag starts in, in this theme.
  static Size hitSizeOf(BuildContext context) => _hit * context.tokens.scaling;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final scaling = context.tokens.scaling;
    // Between a dark column and a light page (Greenhouse by day) no ring suits both: the capsule is
    // halfway between them, seen on either.
    final frame = context.tokens.sidebarBackground, page = context.tokens.color('background');
    final apart = contrastOf(frame.toARGB32(), page.toARGB32()) > 3;
    final between = Color.lerp(frame, page, 0.5)!;
    final rest = apart ? between : colors.mutedForeground.withValues(alpha: 0.55);
    final engaged = apart ? between : colors.foreground.withValues(alpha: 0.85);
    return IgnorePointer(
      child: SizedBox.fromSize(
        size: hitSizeOf(context),
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: active ? 1 : 0),
            duration: context.motion(Motion.light),
            curve: Motion.ease,
            builder: (context, v, _) {
              final size = Size.lerp(_rest, _engaged, v)! * scaling;
              return Container(
                width: size.width,
                height: size.height,
                decoration: ShapeDecoration(
                  color: Color.lerp(rest, engaged, v),
                  shape: context.tokens.pill(
                    side: apart
                        ? BorderSide.none
                        : BorderSide(
                            color: colors.background,
                            width: 1.5 * scaling,
                            strokeAlign: BorderSide.strokeAlignOutside,
                          ),
                  ),
                  shadows: [
                    BoxShadow(
                      color: colors.foreground.withValues(alpha: 0.12),
                      blurRadius: 4 * scaling,
                      offset: Offset(0, scaling),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
