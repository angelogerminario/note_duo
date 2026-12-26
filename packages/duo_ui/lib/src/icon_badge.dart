import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

/// forui's badge with an icon before its words (a task's due date, "Updated from iPad"):
/// forui's has words only. The icon takes the badge's text colour and size.
class IconBadge extends StatelessWidget {
  const IconBadge({
    super.key,
    required this.icon,
    required this.label,
    this.variant = .secondary,
    this.padding,
  });

  final IconData icon;
  final String label;
  final FBadgeVariant variant;

  /// The room round its words; null: forui's.
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => FBadge.raw(
    variant: variant,
    builder: (context, style) {
      final text = style.labelTextStyle;
      return Padding(
        padding: padding ?? style.padding,
        child: IconTheme.merge(
          data: IconThemeData(color: text.color, size: text.fontSize),
          child: DefaultTextStyle.merge(
            style: text,
            child: Row(
              mainAxisSize: .min,
              spacing: (text.fontSize ?? 12) / 3,
              children: [
                Icon(icon),
                Flexible(child: Text(label, maxLines: 1, overflow: .ellipsis)),
              ],
            ),
          ),
        ),
      );
    },
  );
}
