import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'motion.dart';
import 'text_styles.dart';
import 'tokens.dart';
import 'touch.dart';

/// One of a row of choices as a pill (To-do's lists, search's kinds, a card's sections): outlined, the
/// [picked] one tinted. An [icon], the [label] and how many are behind it ([count]).
class PickPill extends StatelessWidget {
  const PickPill({
    super.key,
    this.label,
    this.icon,
    this.count,
    this.picked = false,
    this.semanticsLabel,
    required this.onPress,
  });

  final String? label;
  final IconData? icon;
  final String? count;
  final bool picked;

  /// Said in place of the [label] (a pill with only an [icon]).
  final String? semanticsLabel;
  final VoidCallback? onPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors, tokens = context.tokens;
    return FTappable(
      selected: picked,
      semanticsLabel: semanticsLabel,
      onPress: onPress,
      builder: (context, variants, child) => AnimatedContainer(
        duration: context.motion(Motion.light),
        // Tall enough for a finger.
        constraints: BoxConstraints(
          minHeight: context.isTouch ? 44 : 32,
          minWidth: context.isTouch ? 44 : 32,
          maxWidth: 260,
        ),
        padding: EdgeInsets.symmetric(horizontal: tokens.gap * 1.5, vertical: tokens.gap / 2),
        decoration: ShapeDecoration(
          color: picked
              ? Color.alphaBlend(colors.primary.withValues(alpha: 0.14), colors.card)
              : variants.contains(FTappableVariant.pressed) || variants.contains(FTappableVariant.hovered)
              ? colors.muted
              : colors.card,
          shape: tokens.pill(
            side: BorderSide(color: picked ? colors.primary.withValues(alpha: 0) : colors.border),
          ),
        ),
        child: child,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: tokens.gap / 2,
        children: [
          if (icon case final icon?) Icon(icon, size: 16, color: colors.mutedForeground),
          if (label case final label?)
            Flexible(
              child: Text(label, style: context.text.sm.medium, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          if (count case final count?) Text(count, style: context.text.mutedXs),
        ],
      ),
    );
  }
}
