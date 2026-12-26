import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'new_kinds.dart';
import 'new_tile_sketch.dart';

/// Home's "New" tiles side by side: each a sheet with a sketch of what it makes ([newKinds],
/// [NewTileSketch]) and a round + in its corner, over the icon and the name. They share the row's
/// width, so all are in sight, between [minWidth] and [maxWidth] points each with their insides at the
/// desktop's scale, on every device; where they don't all fit the row scrolls sideways. [inset]
/// is room before the first and after the last, inside the scroll, so the row can run past the
/// page's text and still start where it does.
class NewTiles extends StatelessWidget {
  const NewTiles({super.key, required this.actions, this.inset = 0});

  final HomeActions actions;
  final double inset;

  static const minWidth = 96.0, maxWidth = 150.0;

  /// A tile's sheet: its width over its height.
  static const sheetRatio = 0.82;

  /// Room over and under the row inside its scroll, for a tile lifting under the mouse.
  static const lift = 4.0;

  @override
  Widget build(BuildContext context) {
    // The desktop's scale (1) whatever the device's.
    final scale = 1 / context.tokens.scaling;
    final gap = context.tokens.gap * 1.5 * scale, kinds = newKinds(actions);
    return LayoutBuilder(
      builder: (context, box) {
        final room = (box.maxWidth - 2 * inset - gap * (kinds.length - 1)) / kinds.length;
        final width = room.clamp(minWidth, maxWidth);
        return SingleChildScrollView(
          key: const Key('home-new-tiles'),
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: inset, vertical: lift),
          child: Row(
            spacing: gap,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final k in kinds)
                SizedBox(
                  width: width,
                  child: _NewTile(
                    kind: k.kind,
                    icon: k.icon,
                    label: k.label,
                    onPress: k.make,
                    size: scale,
                    style: context.text.sm.medium,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// One tile: forui's tappable with no look of its own; the sheet lifts a little under the
/// mouse (its line shows) and sinks while pressed.
class _NewTile extends StatelessWidget {
  const _NewTile({
    required this.kind,
    required this.icon,
    required this.label,
    required this.onPress,
    required this.size,
    required this.style,
  });

  final NewKind kind;
  final IconData icon;
  final String label;
  final VoidCallback onPress;

  /// The tile's scale against the device's (its sketch, its +, its padding, its icon).
  final double size;

  /// The name's style.
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final colors = theme.colors;
    final scaling = context.tokens.scaling * size;
    final gap = context.tokens.gap * size;
    final sheet = Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: EdgeInsets.all(gap * 1.5),
            child: CustomPaint(
              painter: NewTileSketch(
                kind,
                colors,
                scaling,
                roundness: context.tokens.roundness,
                shade: context.tokens.revealShade,
              ),
            ),
          ),
        ),
        PositionedDirectional(
          end: gap,
          bottom: gap,
          child: Container(
            width: 26 * scaling,
            height: 26 * scaling,
            decoration: BoxDecoration(color: colors.primary, shape: BoxShape.circle),
            child: Icon(AppIcons.add, size: 14 * scaling, color: colors.primaryForeground),
          ),
        ),
      ],
    );
    return FTappable.static(
      key: Key('home-new-${kind.name}'),
      semanticsLabel: 'New $label',
      excludeSemantics: true,
      onPress: onPress,
      builder: (context, variants, child) {
        final pressed = variants.contains(FTappableVariant.pressed);
        final hovered = variants.contains(FTappableVariant.hovered);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: gap,
          children: [
            AnimatedScale(
              scale: pressed ? 0.97 : (hovered ? 1.02 : 1),
              duration: context.motion(Motion.light),
              curve: Motion.ease,
              child: AnimatedContainer(
                duration: context.motion(Motion.light),
                decoration: BoxDecoration(
                  color: colors.muted,
                  borderRadius: theme.style.borderRadius.lg,
                  border: Border.all(color: hovered ? colors.border : colors.muted),
                ),
                child: child,
              ),
            ),
            Row(
              spacing: gap / 2,
              children: [
                Icon(icon, size: 16 * scaling, color: colors.mutedForeground),
                Flexible(
                  child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
                ),
              ],
            ),
          ],
        );
      },
      child: AspectRatio(aspectRatio: NewTiles.sheetRatio, child: sheet),
    );
  }
}
