import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'motion.dart';

/// How a row of a list shows the pointer over it or a press ([variants], an [FTappable]'s): a grey
/// shape with round corners, [side] in from the list's edges.
class RowPress extends StatelessWidget {
  const RowPress(this.variants, {super.key, this.side = 0, required this.child});

  final Set<FTappableVariant> variants;
  final double side;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final muted = context.theme.colors.muted;
    final lit = variants.contains(FTappableVariant.pressed) || variants.contains(FTappableVariant.hovered);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: side),
      child: AnimatedContainer(
        duration: context.motion(Motion.light),
        decoration: BoxDecoration(
          color: lit ? muted : muted.withValues(alpha: 0),
          borderRadius: context.theme.style.borderRadius.md,
        ),
        child: child,
      ),
    );
  }
}
