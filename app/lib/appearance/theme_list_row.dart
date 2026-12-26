import 'package:flutter/widgets.dart';

import '../design/design.dart';
import 'theme_pick.dart';

/// A theme in the quick list: two letters in its note's font, its name, what it is like ([about]),
/// and its colours by day and by night.
class ThemeListRow extends StatelessWidget {
  const ThemeListRow({
    super.key,
    required this.theme,
    required this.active,
    required this.about,
    required this.onPress,
  });

  final ThemeChoice theme;

  /// The one the app shows now.
  final bool active;
  final bool about;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens, text = context.text, colors = context.theme.colors;
    final note = theme.look.fontsIn(themeBrightness(colors.brightness)).note;
    return FTappable(
      key: Key('theme-row-${theme.id}'),
      semanticsLabel: theme.name,
      semanticsInMutuallyExclusiveGroup: true,
      selected: active,
      onPress: onPress,
      builder: (context, variants, child) => RowPress(active ? const {} : variants, child: child!),
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: active ? colors.secondary : null,
            borderRadius: context.theme.style.borderRadius.md,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 46),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.gap * 1.5, vertical: tokens.gap * 0.75),
              child: Row(
                spacing: tokens.gap * 1.5,
                children: [
                  SizedBox(
                    width: 30 * tokens.scaling,
                    child: Text(
                      'Aa',
                      maxLines: 1,
                      style: text.lg.semiBold.copyWith(fontFamily: fontFamily(note, DefaultFonts.sans)),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(theme.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.sm.medium),
                        if (about && theme.about.isNotEmpty)
                          Text(
                            theme.about,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.mutedXs,
                          ),
                      ],
                    ),
                  ),
                  ThemeSwatches(theme.look),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The quick list's keys, at its foot.
class ThemeListKeys extends StatelessWidget {
  const ThemeListKeys({super.key});

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    Widget keys(List<String> caps, String does) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: gap / 2,
      children: [for (final cap in caps) KeyCap(cap), Text(does)],
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: gap * 1.5, vertical: gap),
      child: DefaultTextStyle.merge(
        style: context.text.mutedSm,
        child: Row(
          spacing: gap * 1.5,
          children: [
            keys(const ['↑', '↓'], 'try'),
            keys(const ['↵'], 'keep'),
            keys(const ['esc'], 'back'),
            const Spacer(),
            keys(const ['→'], 'adjust'),
          ],
        ),
      ),
    );
  }
}
