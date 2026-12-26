import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'text_styles.dart';
import 'tokens.dart';

/// A key as it looks on a keyboard ([label]: 1, Space, `shortcutLabel`'s), on the button it presses.
/// In the colour of the text around it, softer, so it suits every kind of button. Only shown where
/// there are keys; a screen reader skips it.
class KeyCap extends StatelessWidget {
  const KeyCap(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final s = context.tokens.scaling;
    final color = DefaultTextStyle.of(context).style.color ?? context.theme.colors.foreground;
    return ExcludeSemantics(
      child: Container(
        constraints: BoxConstraints(minWidth: 22 * s, minHeight: 22 * s),
        padding: EdgeInsets.symmetric(horizontal: 6 * s),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          border: Border.all(color: color.withValues(alpha: 0.2)),
          borderRadius: BorderRadius.all(context.tokens.corner(5)),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            label,
            maxLines: 1,
            style: context.text.xs.medium.copyWith(color: color.withValues(alpha: 0.7), height: 1.2),
          ),
        ),
      ),
    );
  }
}
