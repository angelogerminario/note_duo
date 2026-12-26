import 'package:flutter/widgets.dart';

import 'text_styles.dart';
import 'tokens.dart';

/// In place of what a page or a list has nothing of: the app's [picture], what there isn't ([title], a
/// few words) and, where one can be made, the button that does ([action]). Centred in the room it has;
/// larger text on a small phone scrolls. In a sliver: [EmptySliver].
class EmptyPage extends StatelessWidget {
  const EmptyPage({super.key, required this.picture, required this.title, this.action});

  /// Decoration: a screen reader passes over it.
  final Widget picture;
  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) =>
      Center(child: SingleChildScrollView(primary: false, child: _content(context)));

  Widget _content(BuildContext context) {
    final gap = context.tokens.gap;
    return Padding(
      padding: EdgeInsets.all(context.tokens.padding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: picture),
          SizedBox(height: gap * 1.5),
          Text(title, textAlign: TextAlign.center, style: context.text.sm.medium),
          if (action case final action?) ...[SizedBox(height: gap * 1.5), action],
        ],
      ),
    );
  }
}

/// [page] in the middle of the room a page's slivers leave; where there is none, after them.
class EmptySliver extends StatelessWidget {
  const EmptySliver(this.page, {super.key});

  final EmptyPage page;

  @override
  Widget build(BuildContext context) => SliverFillRemaining(
    hasScrollBody: false,
    child: Center(
      child: KeyedSubtree(key: page.key, child: page._content(context)),
    ),
  );
}
