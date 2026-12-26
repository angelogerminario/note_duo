import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'text_styles.dart';
import 'tokens.dart';

/// A round icon button: forui's icon button with its shape made a circle, [diameter] wide (times
/// the Size option's scale). Plain, it is forui's secondary button (a sheet's ×); [floating] over
/// content, the outline one with a soft shadow (the sidebar's Settings); or another [variant] (the
/// audio page's play, primary; its 15 s back and on, ghost).
class RoundButton extends StatelessWidget {
  const RoundButton({
    super.key,
    required this.icon,
    required this.onPress,
    required this.semanticsLabel,
    this.diameter = 36,
    this.floating = false,
    this.variant,
    this.iconSize,
    this.badge,
  });

  final IconData icon;
  final VoidCallback? onPress;
  final String semanticsLabel;
  final double diameter;
  final bool floating;
  final FButtonVariant? variant;

  /// The icon's size (times the Size option's scale); null: the button's own.
  final double? iconSize;

  /// A few characters drawn small in the icon's middle (the 15 in a skip's arrow).
  final String? badge;

  /// Its size here: [diameter] times the Size option's scale.
  static double sizeOf(BuildContext context, double diameter) => diameter * context.tokens.scaling;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final size = sizeOf(context, diameter);
    final side = floating
        ? BorderSide(color: theme.colors.border, width: theme.style.borderWidth)
        : BorderSide.none;
    final scaling = context.tokens.scaling, iconSize = this.iconSize;
    return FButton.icon(
      variant: variant ?? (floating ? .outline : .secondary),
      semanticsLabel: semanticsLabel,
      onPress: onPress,
      style: .delta(
        decoration: .delta([
          .all(
            .shapeDelta(
              shape: CircleBorder(side: side),
              shadows: floating ? _shadow(theme.colors) : null,
            ),
          ),
        ]),
        iconContentStyle: .delta(
          constraints: BoxConstraints.tight(Size.square(size)),
          padding: const .value(EdgeInsets.zero),
        ),
      ),
      child: switch (badge) {
        null => Icon(icon, size: iconSize == null ? null : iconSize * scaling),
        final badge => Stack(
          alignment: Alignment.center,
          children: [
            Icon(icon, size: iconSize == null ? null : iconSize * scaling),
            // ExcludeSemantics: the button says what it does.
            ExcludeSemantics(
              child: Text(
                badge,
                style: context.text.xs2.semiBold.copyWith(
                  fontSize: (iconSize ?? 20) * scaling * 0.32,
                  height: 1,
                  color: IconTheme.of(context).color,
                ),
              ),
            ),
          ],
        ),
      },
    );
  }

  /// shadcn/ui's `shadow-md`, darker on a dark page.
  static List<BoxShadow> _shadow(FColors colors) {
    final dark = colors.brightness == Brightness.dark;
    return [
      BoxShadow(
        color: Color(dark ? 0x66000000 : 0x1A000000),
        offset: const Offset(0, 4),
        blurRadius: 6,
        spreadRadius: -1,
      ),
      BoxShadow(
        color: Color(dark ? 0x4D000000 : 0x1A000000),
        offset: const Offset(0, 2),
        blurRadius: 4,
        spreadRadius: -2,
      ),
    ];
  }
}
