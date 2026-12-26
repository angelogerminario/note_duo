import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'motion.dart';
import 'text_styles.dart';
import 'tokens.dart';

/// The pieces of a toolbar over the keyboard (the editor's) and of the canvas's bars: one floating
/// bar of buttons (the "pill") on every device, a phone too. A button that opens a page of the
/// toolbar has a small "›"; on that page a chip with "‹" and the button's icon leads back.

/// The toolbars' sizes and corners.
abstract final class ToolbarMetrics {
  /// A bar's height.
  static const height = 48.0;

  /// How far its buttons keep inside it.
  static const inset = 4.0;

  /// A button's height in the bar.
  static const buttonHeight = height - 2 * inset;

  /// A floating bar's corners (the pill, the canvas's bars): Apple's continuous ones, a rounded
  /// superellipse as forui's own buttons and popovers have, forui's large radius.
  static BorderRadius barRadius(BuildContext context) => context.theme.style.borderRadius.lg;

  /// A button's pressed or lit fill: concentric with the bar's corners, [inset] inside them
  /// (14 − 4 = forui's medium radius, a quarter of the button, about an app icon's).
  static BorderRadius buttonRadius(BuildContext context) =>
      BorderRadius.all(Radius.circular(math.max(0, barRadius(context).topLeft.x - inset)));
}

/// Which way a toolbar's buttons run ([ToolbarPill.axis]): its dividers and back chip follow.
class ToolbarAxis extends InheritedWidget {
  const ToolbarAxis({super.key, required this.axis, required super.child});

  final Axis axis;

  /// The axis of the bar [context] is in; across when in none.
  static Axis of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ToolbarAxis>()?.axis ?? Axis.horizontal;

  @override
  bool updateShouldNotify(ToolbarAxis oldWidget) => axis != oldWidget.axis;
}

/// The toolbar: one bar floating over the note (or a canvas's board), a hairline border
/// around it, with the toolbar's corners ([ToolbarMetrics.barRadius]). Its buttons run across, or
/// down when [axis] is vertical (a canvas's bar on a side): [ToolbarAxis] tells its parts.
class ToolbarPill extends StatelessWidget {
  const ToolbarPill({super.key, required this.child, this.axis = Axis.horizontal, this.fill, this.shadows});

  /// How far the note's bar floats over the keyboard (or its area's bottom).
  static const lift = 12.0;

  final Widget child;
  final Axis axis;

  /// Its colour: the page's background without one (a menu: the popover's).
  final Color? fill;

  /// Under it (a menu: the theme's `shadow-md`); none without.
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final radius = ToolbarMetrics.barRadius(context);
    return Container(
      constraints: axis == Axis.horizontal
          ? const BoxConstraints(minHeight: ToolbarMetrics.height)
          : const BoxConstraints(minWidth: ToolbarMetrics.height),
      decoration: shadows == null
          ? null
          : ShapeDecoration(
              shape: RoundedSuperellipseBorder(borderRadius: radius),
              shadows: shadows,
            ),
      foregroundDecoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(
          borderRadius: radius,
          side: BorderSide(color: context.theme.colors.border),
        ),
      ),
      child: ClipRSuperellipse(
        borderRadius: radius,
        child: ColoredBox(
          color: fill ?? context.theme.colors.background,
          child: Padding(
            padding: const EdgeInsets.all(ToolbarMetrics.inset),
            child: ToolbarAxis(axis: axis, child: child),
          ),
        ),
      ),
    );
  }
}

/// A toolbar button: [icon] (an `Icon` or any widget sized by the `IconTheme`), a fill behind it
/// while pressed (the toolbar's corners, [ToolbarMetrics.buttonRadius]), a springy press. [opens]
/// marks one that opens a page (a small "›" after the icon); [lit], one for what the selection
/// already is (a filled pill in the theme's primary colour; "selected" to VoiceOver); [primary], a
/// page's main action in the same fill. With [text] the label shows after the icon and the button
/// is as wide as both (a phone's page toolbar, `PageToolbar`). Off without [onPress].
class ToolbarButton extends StatelessWidget {
  const ToolbarButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPress,
    this.width = 40,
    this.height = ToolbarMetrics.buttonHeight,
    this.opens = false,
    this.lit = false,
    this.primary = false,
    this.text,
  });

  final Widget icon;
  final String label;
  final VoidCallback? onPress;
  final double width, height;
  final bool opens;
  final bool lit;
  final bool primary;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final on = onPress != null;
    return toolbarTip(
      label,
      FTappable(
        style: _press,
        semanticsLabel: label,
        selected: lit,
        onPress: onPress,
        builder: (context, variants, _) {
          final pressed =
              variants.contains(FTappableVariant.pressed) || variants.contains(FTappableVariant.hovered);
          final lit = on && (primary || variants.contains(FTappableVariant.selected));
          final ink = lit
              ? colors.primaryForeground
              : on
              ? colors.foreground
              : context.tokens.greyed;
          final fill = lit
              ? colors.primary
              : pressed && on
              ? colors.secondary
              : colors.secondary.withValues(alpha: 0);
          return AnimatedContainer(
            duration: context.motion(Motion.light),
            curve: Curves.easeOut,
            // The "›" fits a square button; across it gets room of its own.
            width: text != null
                ? null
                : width + (opens && ToolbarAxis.of(context) == Axis.horizontal ? 8 : 0),
            height: height,
            decoration: ShapeDecoration(
              color: fill,
              shape: RoundedSuperellipseBorder(borderRadius: ToolbarMetrics.buttonRadius(context)),
            ),
            // Smaller in a narrow button (a card being edited on a canvas), never cut.
            padding: text != null
                ? EdgeInsetsDirectional.only(start: primary ? 10 : 8, end: primary ? 13 : 8)
                : const EdgeInsets.symmetric(horizontal: 2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: ink),
                duration: context.motion(Motion.light),
                curve: Curves.easeOut,
                builder: (context, ink, _) => IconTheme.merge(
                  data: IconThemeData(color: ink, size: 20),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      icon,
                      if (text case final text?) ...[
                        const SizedBox(width: 7),
                        Text(text, style: context.text.md.semiBold.copyWith(color: ink)),
                      ],
                      // On a lit button (the picked pen) in its icon's color, which shows there.
                      if (opens)
                        Icon(FLucideIcons.chevronRight, size: 11, color: lit ? null : colors.mutedForeground),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A sub-page's first item: "‹" and the icon of the button that opened it, on a filled
/// button's shape (where you are, and the way back).
class ToolbarBackChip extends StatelessWidget {
  const ToolbarBackChip({super.key, required this.icon, required this.onPress});

  /// The icon of the button that opened the page (an `Icon`, or any widget sized by the
  /// `IconTheme`).
  final Widget icon;
  final VoidCallback onPress;

  /// Its length along the bar.
  static const width = 58.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final across = ToolbarAxis.of(context) == Axis.horizontal;
    final pieces = [
      Icon(
        across ? FLucideIcons.chevronLeft : FLucideIcons.chevronUp,
        size: 16,
        color: colors.mutedForeground,
      ),
      IconTheme.merge(
        data: IconThemeData(color: colors.secondaryForeground, size: 20),
        child: icon,
      ),
    ];
    return toolbarTip(
      'Back',
      FTappable(
        style: _press,
        semanticsLabel: 'Back',
        onPress: onPress,
        builder: (context, variants, _) => Container(
          width: across ? width : ToolbarMetrics.buttonHeight,
          height: across ? ToolbarMetrics.buttonHeight : width,
          decoration: ShapeDecoration(
            color: variants.contains(FTappableVariant.pressed) ? colors.border : colors.secondary,
            shape: RoundedSuperellipseBorder(borderRadius: ToolbarMetrics.buttonRadius(context)),
          ),
          child: across
              ? Row(mainAxisAlignment: MainAxisAlignment.center, children: pieces)
              : Column(mainAxisAlignment: MainAxisAlignment.center, children: pieces),
        ),
      ),
    );
  }
}

/// "Aa", iOS's sign for text formatting (Lucide's `a-large-small` reads "AA"): the app's
/// type, coloured and sized like the icons around it.
class TextFormatGlyph extends StatelessWidget {
  const TextFormatGlyph({super.key});

  @override
  Widget build(BuildContext context) {
    final icon = IconTheme.of(context);
    final size = icon.size ?? 20;
    return SizedBox(
      width: size + 4,
      height: size,
      child: Center(
        child: Text(
          'Aa',
          textScaler: TextScaler.noScaling,
          style: context.text.md.semiBold.copyWith(color: icon.color, fontSize: size * 0.9, height: 1),
        ),
      ),
    );
  }
}

/// A thin line between a capsule's groups: upright in a bar across, flat in an upright one.
class ToolbarDivider extends StatelessWidget {
  const ToolbarDivider({super.key});

  /// Its length along the bar.
  static const width = 13.0;

  @override
  Widget build(BuildContext context) {
    final line = ColoredBox(color: context.theme.colors.border);
    return ToolbarAxis.of(context) == Axis.horizontal
        ? SizedBox(
            width: width,
            child: Center(child: SizedBox(width: 1, height: 20, child: line)),
          )
        : SizedBox(
            height: width,
            child: Center(child: SizedBox(width: 20, height: 1, child: line)),
          );
  }
}

/// [child] with [label] in a tooltip while a pointer hovers it (the Mac, an iPad's trackpad);
/// not on a long press: a finger only presses the buttons.
Widget toolbarTip(String label, Widget child) =>
    FTooltip(longPress: false, tipBuilder: (context, _) => Text(label), child: child);

/// The press: a deeper dip than forui's 3 % and a springy return, as iOS's toolbar buttons.
final _press = FTappableStyleDelta.delta(
  motion: FTappableMotionDelta.delta(
    bounceTween: const FImmutableTween(begin: 1.0, end: 0.82),
    bounceFloor: () => null,
    bounceUpDuration: Motion.bounce,
    // The release runs the animation backwards: a flipped spring overshoots past full size.
    bounceUpCurve: Motion.bounceUp,
  ),
);
