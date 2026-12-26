import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:theme_files/theme_files.dart';

import 'menus.dart';
import 'picked_ring.dart';
import 'text_styles.dart';
import 'theme_sketch.dart';
import 'tokens.dart';
import 'touch.dart';

/// A theme to pick: its [ThemeSketch] in the app's mode, its [name] under it; a ring, a tick on it and a
/// bold name when [inUse]. A tap picks it; [menu], when it has one, opens with a right click or a long
/// press. As wide as it is given; the ring is drawn outside that ([PickedRing.outside]). Keys:
/// `theme-card-<id>`, `theme-in-use-<id>` on the tick.
class ThemeCard extends StatelessWidget {
  const ThemeCard({
    super.key,
    required this.id,
    required this.name,
    required this.doc,
    this.inUse = false,
    required this.onPress,
    this.menu = const [],
  });

  final String id, name;

  /// The whole theme (over the default).
  final ThemeDoc doc;
  final bool inUse;
  final VoidCallback onPress;
  final List<FItemGroupMixin> menu;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme, tokens = context.tokens;
    // Four of them across a phone, eight across a window: the smallest text that reads there.
    final style = context.isTouch ? context.text.xs2 : context.text.xs;
    final card = FTappable(
      key: Key('theme-card-$id'),
      semanticsLabel: [name, if (inUse) 'in use'].join(', '),
      semanticsInMutuallyExclusiveGroup: true,
      selected: inUse,
      onPress: () => pickWithTap(context, inUse ? null : onPress),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: PickedRing.width + PickedRing.gap + 2,
          children: [
            PickedRing(
              picked: inUse,
              radius: theme.style.borderRadius.md,
              outside: true,
              child: Stack(
                children: [
                  ThemeSketch(doc, theme.colors.brightness),
                  if (inUse)
                    PositionedDirectional(
                      end: tokens.gap / 2,
                      bottom: tokens.gap / 2,
                      child: _Tick(key: Key('theme-in-use-$id')),
                    ),
                ],
              ),
            ),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: inUse ? style.semiBold : style,
            ),
          ],
        ),
      ),
    );
    return menu.isEmpty ? card : AppContextMenu(menu: menu, child: card);
  }
}

/// The theme in use, on its picture: a tick in the accent.
class _Tick extends StatelessWidget {
  const _Tick({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return SizedBox.square(
      dimension: 16,
      child: DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, color: colors.primary),
        child: Icon(FLucideIcons.check, size: 11, color: colors.primaryForeground),
      ),
    );
  }
}
