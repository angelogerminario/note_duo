import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart' show FBuildContext;

import 'text_styles.dart';
import 'tokens.dart';

/// A page's content column: centred, at most the page width (internal DESIGN §4), as wide as it can
/// be up to that. Home, a tag's page and the note view lay their content in one.
class PageColumn extends StatelessWidget {
  const PageColumn({super.key, required this.child});

  /// The column's widest (internal DESIGN §4: the page width setting's default, Small).
  static const double maxWidth = 700;

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: maxWidth),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

/// A message in place of a page (a note that can't be opened, a page kind that comes later):
/// an icon, a title and why, centred.
class PageMessage extends StatelessWidget {
  const PageMessage({super.key, this.icon, this.picture, required this.title, required this.message, this.action});

  final IconData? icon;

  /// In place of [icon], as an empty page's.
  final Widget? picture;
  final String title;
  final String message;

  /// A button under the message (Restore).
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final muted = context.theme.colors.mutedForeground;
    return Center(
      // Large text on a small phone: it scrolls where it doesn't fit.
      child: SingleChildScrollView(
        primary: false,
        padding: EdgeInsets.all(context.tokens.padding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (picture case final picture?)
              ExcludeSemantics(child: picture)
            else
              Icon(icon, size: 24 * context.tokens.scaling, color: muted),
            SizedBox(height: picture == null ? gap : gap * 1.5),
            Text(title, textAlign: TextAlign.center, style: context.text.lg.semiBold),
            SizedBox(height: gap / 2),
            Text(message, textAlign: TextAlign.center, style: context.text.mutedSm),
            if (action case final action?) ...[SizedBox(height: gap * 1.5), action],
          ],
        ),
      ),
    );
  }
}
