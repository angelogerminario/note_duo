import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'motion.dart';

// Choices shown as pictures: a ring around the one chosen.

/// A picture among others to pick from: [child] in corners of [radius] with a hairline around it,
/// and when [picked] a ring in [color] (the theme's primary) set off from it.
class PickedRing extends StatelessWidget {
  const PickedRing({
    super.key,
    required this.picked,
    required this.radius,
    this.color,
    this.outside = false,
    required this.child,
  });

  final bool picked;

  /// The picture's corners; the ring's are concentric.
  final BorderRadius radius;
  final Color? color;

  /// The ring is drawn over what is around the picture, with no room kept for it: the picture lines up
  /// with the page's text.
  final bool outside;
  final Widget child;

  /// The ring's width and its space from the picture: the room kept around it, ring or not.
  static const width = 2.0, gap = 2.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final square = radius.topLeft.x == 0;
    const around = width + gap;
    final ring = square ? radius : radius + BorderRadius.circular(around);
    return Stack(
      clipBehavior: outside ? Clip.none : Clip.hardEdge,
      children: [
        Positioned.fill(
          left: outside ? -around : 0,
          top: outside ? -around : 0,
          right: outside ? -around : 0,
          bottom: outside ? -around : 0,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: picked ? 1 : 0,
              duration: context.motion(Motion.light),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: ring,
                  border: Border.all(color: color ?? colors.primary, width: width),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: outside ? EdgeInsets.zero : const EdgeInsets.all(around),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: colors.border, width: context.theme.style.borderWidth),
            ),
            child: ClipRRect(borderRadius: radius, child: child),
          ),
        ),
      ],
    );
  }
}

/// Runs [pick] with the theme's light tap (Haptic Feedback off silences it); nothing for null: the
/// one chosen already.
void pickWithTap(BuildContext context, VoidCallback? pick) {
  if (pick == null) return;
  context.theme.hapticFeedback.selectionClick().ignore();
  pick();
}
