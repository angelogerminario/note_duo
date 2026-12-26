import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'editor_styles.dart';

/// An embed's card, the width of the line: its icon, its whole name where there is room for it, a
/// detail, its buttons at the edge (a chevron that folds it, the arrow that opens the file), [body]
/// under them.
class EmbedCard extends StatelessWidget {
  const EmbedCard({
    super.key,
    required this.icon,
    required this.title,
    this.part,
    this.detail,
    this.missing = false,
    this.folded,
    this.onFold,
    this.onOpen,
    this.body,
  });

  final IconData icon;
  final String title;

  /// The heading or block embedded, after the name.
  final String? part;
  final String? detail;

  /// Nothing answers to it: its name is dimmed.
  final bool missing;

  /// Whether it is folded; null: it doesn't fold.
  final bool? folded;
  final VoidCallback? onFold, onOpen;
  final Widget? body;

  @override
  Widget build(BuildContext context) {
    final target = context.isTouch ? EditorStyles.fingerTarget : null;
    final e = EditorStyles.of(context), style = e.body, size = style.fontSize ?? 17;
    return SizedBox(
      width: double.infinity,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: e.cardSpace),
        child: FCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsetsDirectional.only(start: e.gap * 1.25, end: e.gap / 4),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: e.gap * 4.5),
                  child: Row(
                    children: [
                      Icon(icon, size: size * 0.9, color: e.dim),
                      SizedBox(width: e.gap * 0.75),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            text: title,
                            style: missing
                                ? style.copyWith(color: e.dim)
                                : style.copyWith(fontWeight: FontWeight.w600),
                            children: [
                              if (part case final part?)
                                TextSpan(
                                  text: ' › $part',
                                  style: style.copyWith(color: e.dim, fontWeight: FontWeight.w400),
                                ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (detail case final detail?)
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: e.gap / 2),
                          child: Text(
                            detail,
                            style: style.copyWith(color: e.dim, fontSize: size * 0.8),
                          ),
                        ),
                      if (folded case final folded?)
                        ChromeButton(
                          key: const ValueKey('embed-fold'),
                          icon: folded ? FLucideIcons.chevronDown : FLucideIcons.chevronUp,
                          semanticsLabel: folded ? 'Unfold' : 'Fold',
                          size: target,
                          onPress: onFold,
                        ),
                      if (onOpen != null)
                        ChromeButton(
                          icon: AppIcons.open,
                          semanticsLabel: 'Open',
                          size: target,
                          onPress: onOpen,
                        ),
                    ],
                  ),
                ),
              ),
              ?body,
            ],
          ),
        ),
      ),
    );
  }
}
