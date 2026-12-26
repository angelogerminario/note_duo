import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

/// forui's tile group (its frame, lines, label and footnote, the slide from tile to tile) with its
/// tiles in a plain column. forui builds a group that stands alone as a scroll view of its own (a
/// `CustomScrollView`, shrink-wrapped), for a group with a `maxHeight` that scrolls inside a page;
/// a group of a page's rows never does: it only cost a viewport and a scroll position each, and
/// those took a drag meant for the page (and its kept offset). A group that should scroll in a box
/// of its own stays [FTileGroup]. Inside another group, forui's own is a column already.
class TileGroup extends StatelessWidget {
  const TileGroup({
    super.key,
    required this.children,
    this.label,
    this.description,
    this.enabled,
    this.divider = FItemDivider.full,
    this.semanticsLabel,
  });

  final List<FTileMixin> children;
  final Widget? label;
  final Widget? description;
  final bool? enabled;
  final FItemDivider divider;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    if (FInheritedItemData.maybeOf(context) != null) {
      return FTileGroup(
        label: label,
        description: description,
        enabled: enabled,
        divider: divider,
        semanticsLabel: semanticsLabel,
        children: children,
      );
    }
    final style = FTileGroupStyleData.of(context);
    final on = enabled ?? true;
    Widget rows = FTileGroupStyleData(
      style: style,
      child: _rows(
        children,
        styles: .raw(style.tileStyles.base, style.tileStyles.variants),
        enabled: on,
        dividerColor: style.dividerColor,
        dividerWidth: style.dividerWidth,
        divider: divider,
      ),
    );
    if (style.slideableTiles.resolve({context.platformVariant})) {
      rows = FTappableGroup(slidePressHapticFeedback: style.slidePressHapticFeedback, child: rows);
    }
    return FLabel(
      style: style,
      layout: .vertical,
      variants: {if (!on) .disabled},
      label: label,
      description: description,
      child: _framed(context, style.decoration, semanticsLabel, rows),
    );
  }
}

/// forui's item group with its items in a plain column, as [TileGroup]: for a group of a page's
/// rows. A menu's list, which scrolls when it is taller than its room, stays [FItemGroup]; a group
/// inside it is a column already.
class ItemGroup extends StatelessWidget {
  const ItemGroup({
    super.key,
    required this.children,
    this.enabled,
    this.divider = FItemDivider.none,
    this.semanticsLabel,
  });

  final List<FItemMixin> children;
  final bool? enabled;
  final FItemDivider divider;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    if (FInheritedItemData.maybeOf(context) != null) {
      return FItemGroup(
        enabled: enabled,
        divider: divider,
        semanticsLabel: semanticsLabel,
        children: children,
      );
    }
    final style = FItemGroupStyleData.of(context);
    Widget rows = FItemGroupStyleData(
      style: style,
      child: _rows(
        children,
        styles: style.itemStyles,
        spacing: style.spacing,
        enabled: enabled ?? true,
        dividerColor: style.dividerColor,
        dividerWidth: style.dividerWidth,
        divider: divider,
      ),
    );
    if (style.slideableItems.resolve({context.platformVariant})) {
      rows = FTappableGroup(slidePressHapticFeedback: style.slidePressHapticFeedback, child: rows);
    }
    return _framed(context, style.decoration, semanticsLabel, rows);
  }
}

/// The rows, each told its place (its line under it, the last without).
Widget _rows(
  List<Widget> children, {
  required FVariants<FItemVariantConstraint, FItemVariant, FItemStyle, FItemStyleDelta> styles,
  required bool enabled,
  required FVariants<FItemGroupVariantConstraint, FItemGroupVariant, Color, Delta> dividerColor,
  required double dividerWidth,
  required FItemDivider divider,
  double? spacing,
}) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (final (index, child) in children.indexed)
      FInheritedItemData.merge(
        styles: styles,
        spacing: spacing,
        enabled: enabled,
        intrinsicWidth: false,
        dividerColor: dividerColor,
        dividerWidth: dividerWidth,
        divider: divider,
        index: index,
        last: index == children.length - 1,
        child: child,
      ),
  ],
);

/// The group's frame, the rows clipped inside its border.
Widget _framed(BuildContext context, Decoration decoration, String? semanticsLabel, Widget rows) {
  final framed = DecoratedBox(
    decoration: decoration,
    child: ClipPath(
      clipper: _InsideBorder(decoration, Directionality.maybeOf(context) ?? TextDirection.ltr),
      child: rows,
    ),
  );
  return semanticsLabel == null ? framed : Semantics(container: true, label: semanticsLabel, child: framed);
}

/// Clips to the inside of a decoration's border, its corners followed (forui's own clipper is
/// internal).
class _InsideBorder extends CustomClipper<Path> {
  const _InsideBorder(this.decoration, this.direction);

  final Decoration decoration;
  final TextDirection direction;

  @override
  Path getClip(Size size) {
    final rect = Offset.zero & size;
    return switch (decoration) {
      ShapeDecoration(:final shape) => shape.getInnerPath(rect, textDirection: direction),
      BoxDecoration(:final shape, :final border?, :final borderRadius) => switch (shape) {
        BoxShape.circle => CircleBorder(side: border.top).getInnerPath(rect, textDirection: direction),
        BoxShape.rectangle when borderRadius != null => RoundedRectangleBorder(
          side: border.top,
          borderRadius: borderRadius,
        ).getInnerPath(rect, textDirection: direction),
        BoxShape.rectangle => border.getInnerPath(rect, textDirection: direction),
      },
      final decoration => decoration.getClipPath(rect, direction),
    };
  }

  @override
  bool shouldReclip(_InsideBorder old) => old.decoration != decoration || old.direction != direction;
}
