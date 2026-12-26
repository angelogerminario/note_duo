import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'motion.dart';
import 'text_styles.dart';
import 'tokens.dart';
import 'toolbar_parts.dart';

/// A toolbar's button with its [name] under its icon, for a thumb: as wide as its room, never cut
/// (smaller for a larger text size). [lit]: what the selection already is; [tinted]: a door that is
/// open, or says what the selection is; off without [onPress].
/// [label]: what VoiceOver says, when the name is short for it.
class ToolbarNamedButton extends StatelessWidget {
  const ToolbarNamedButton({
    super.key,
    required this.icon,
    required this.name,
    required this.onPress,
    this.label,
    this.lit = false,
    this.tinted = false,
    this.destructive = false,
    this.tall = height,
  });

  final Widget icon;
  final String name;
  final String? label;
  final VoidCallback? onPress;
  final bool lit, tinted, destructive;

  /// How high it is: [height], more where there is room (a panel's grid).
  final double tall;

  static const height = 52.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors, tokens = context.tokens, gap = tokens.gap;
    return FTappable(
      semanticsLabel: label ?? name,
      excludeSemantics: true,
      selected: lit || tinted,
      onPress: onPress,
      builder: (context, variants, _) {
        final on = variants.contains(FTappableVariant.pressed) || variants.contains(FTappableVariant.hovered);
        final ink = onPress == null
            ? tokens.greyed
            : lit
            ? colors.primaryForeground
            : tinted
            ? tokens.link
            : destructive
            ? colors.destructive
            : colors.foreground;
        return AnimatedContainer(
          duration: context.motion(Motion.light),
          height: tall,
          // No room kept at its sides: a word that nearly fits would shrink, and stand out of line.
          decoration: ShapeDecoration(
            color: lit
                ? colors.primary
                : tinted
                ? tokens.tag
                : on
                ? colors.secondary
                : colors.secondary.withValues(alpha: 0),
            shape: RoundedSuperellipseBorder(borderRadius: ToolbarMetrics.buttonRadius(context)),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: gap / 4,
              children: [
                IconTheme.merge(
                  data: IconThemeData(color: ink, size: 20),
                  child: icon,
                ),
                Text(name, maxLines: 1, style: context.text.xs.copyWith(color: ink)),
              ],
            ),
          ),
        );
      },
    );
  }
}
