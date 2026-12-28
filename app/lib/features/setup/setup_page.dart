import 'package:flutter/widgets.dart';

import '../../design/design.dart';

/// A page of the first setup: [picture], [title] with what it is about ([detail]) and [children] under
/// it, then its buttons: [next] and, where there is another way, [other]. The words and the picture
/// change with a fade as another page takes its place; the buttons stay.
class SetupPage extends StatelessWidget {
  const SetupPage({
    super.key,
    required this.id,
    required this.picture,
    this.pictureShare = 0.44,
    required this.title,
    this.detail,
    this.onBack,
    this.children = const [],
    required this.next,
    this.other,
  });

  /// Its keys: `setup-<id>`, `setup-<id>-next`, `setup-<id>-other`.
  final String id;

  /// One that is the same on the next page (its type and key) stays where it is.
  final Widget picture;
  final double pictureShare;
  final String title;
  final String? detail;
  final VoidCallback? onBack;
  final List<Widget> children;

  /// A button: its words and what it does; null: not now, something is waited for.
  final (String, VoidCallback?) next;
  final (String, VoidCallback?)? other;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final (nextTitle, onNext) = next;
    return ScenePage(
      picture: _Ground(child: picture),
      pictureShare: pictureShare,
      actions: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap,
        children: [
          FButton(key: Key('setup-$id-next'), size: .lg, onPress: onNext, child: _Words(nextTitle)),
          if (other case (final title, final onPress))
            FButton(
              key: Key('setup-$id-other'),
              variant: .outline,
              size: .lg,
              onPress: onPress,
              child: _Words(title),
            ),
        ],
      ),
      child: LightMorphPages(
        child: Column(
          key: Key('setup-$id'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap * 2,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: [
                // In very large text a title of one long word still fits its line.
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.35,
                  child: PanelTitle(title, onBack: onBack, style: context.text.title.copyWith(height: 1.25)),
                ),
                if (detail case final detail?)
                  Text(detail, style: context.text.md.copyWith(color: context.theme.colors.mutedForeground)),
              ],
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// A button's words, on two lines where the text is too large for one.
class _Words extends StatelessWidget {
  const _Words(this.words);

  final String words;

  @override
  Widget build(BuildContext context) => Flexible(child: Text(words, textAlign: TextAlign.center));
}

/// The picture on the accent's tint, as on the first launch's page; another picture fades in.
class _Ground extends StatelessWidget {
  const _Ground({required this.child});

  final Widget child;

  /// Less height than this has no picture.
  static const _least = 110.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final dark = colors.brightness == Brightness.dark;
    return ColoredBox(
      color: Color.alphaBlend(colors.primary.withValues(alpha: dark ? 0.16 : 0.12), colors.background),
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: ExcludeFocus(
            child: ClipRect(
              child: LayoutBuilder(
                builder: (context, box) => box.maxHeight - MediaQuery.paddingOf(context).top < _least
                    ? const SizedBox.expand()
                    : FadeNew(over: Motion.screen, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
