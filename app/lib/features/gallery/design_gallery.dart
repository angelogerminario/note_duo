import 'package:duo_ui/catalog.dart';
import 'package:flutter/widgets.dart';

import '../../appearance/appearance.dart';
import '../../design/design.dart';

/// The design language on one scrolling page: the appearance picker, then the component library's
/// catalog (`package:duo_ui/catalog.dart`: every component in each of its states), to judge a theme
/// or a change on the device. Mock content only; the app's screens and the test vault notes show
/// the rest.
class DesignGallery extends StatelessWidget {
  const DesignGallery({super.key, required this.buildStamp});

  final String buildStamp;

  @override
  Widget build(BuildContext context) {
    final pad = context.tokens.padding;
    final navigator = Navigator.of(context);
    Widget sliver(double top, Widget child) => SliverPadding(
      padding: EdgeInsets.fromLTRB(pad, top, pad, 0),
      sliver: SliverToBoxAdapter(child: child),
    );
    return FScaffold(
      childPad: false,
      header: BandHeader(
        title: 'Design',
        backKey: const Key('gallery-back'),
        onBack: navigator.canPop() ? navigator.pop : null,
      ),
      child: CustomScrollView(
        key: const Key('design-gallery'),
        slivers: [
          sliver(
            pad,
            Text(
              buildStamp.isEmpty ? 'Flutter · dev build' : 'Flutter · build $buildStamp',
              style: context.text.mutedSm,
            ),
          ),
          sliver(pad * 2, Text('Appearance', style: context.text.title)),
          sliver(pad * 0.75, const ModeBar()),
          sliver(pad, const ThemeGrid()),
          for (final (group, parts) in catalog) ...[
            sliver(pad * 2.5, Text(group, style: context.text.title)),
            for (final part in parts) sliver(pad * 1.5, _Part(part)),
          ],
          SliverToBoxAdapter(child: SizedBox(height: pad * 2 + MediaQuery.paddingOf(context).bottom)),
        ],
      ),
    );
  }
}

/// A part of the catalog under its title and what to look for.
class _Part extends StatelessWidget {
  const _Part(this.part);

  final CatalogPart part;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(part.title, style: context.text.heading),
      if (part.about case final about?) Text(about, style: context.text.mutedSm),
      SizedBox(height: context.tokens.gap * 1.5),
      Builder(key: part.key, builder: part.builder),
    ],
  );
}
