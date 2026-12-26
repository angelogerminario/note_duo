import 'package:flutter/widgets.dart';

import '../text_styles.dart';
import '../tokens.dart';

/// One entry of the catalog: some components that belong together, in each of their states.
@immutable
final class CatalogPart {
  const CatalogPart({
    required this.id,
    required this.title,
    this.about,
    required this.shows,
    this.opens = const {},
    required this.builder,
  });

  /// Its key on the page (`catalog-<id>`).
  final String id;
  final String title;

  /// What to look for, where the look alone doesn't say.
  final String? about;

  /// The components on the page, and the ones its buttons open over it (forui's selects and date
  /// and time fields left out: their types are private).
  final Set<Type> shows, opens;

  final WidgetBuilder builder;

  Key get key => Key('catalog-$id');
}

/// A component in one state, its name above it. [off]: it can't be used in this state, and must
/// say so to a screen reader too.
class CatalogState extends StatelessWidget {
  const CatalogState(this.name, this.child, {super.key, this.off = false});

  final String name;
  final bool off;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    spacing: context.tokens.gap / 2,
    children: [
      Text(name, style: context.text.mutedXs),
      // A part of its own for a screen reader too.
      Semantics(container: true, explicitChildNodes: true, child: child),
    ],
  );
}

/// States side by side, wrapping where the page is narrow.
class CatalogStates extends StatelessWidget {
  const CatalogStates(this.states, {super.key});

  final List<Widget> states;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    return Wrap(
      spacing: gap * 2,
      runSpacing: gap * 1.5,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: states,
    );
  }
}

/// States under each other, as wide as the page (fields, rows, alerts, bars).
class CatalogColumn extends StatelessWidget {
  const CatalogColumn(this.states, {super.key});

  final List<Widget> states;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: context.tokens.gap * 1.5,
    children: states,
  );
}

/// What a sample's button does: nothing.
void catalogPress() {}
