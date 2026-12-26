import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'motion.dart';
import 'text_styles.dart';
import 'tokens.dart';
import 'toolbar_parts.dart';

/// A flat toolbar across a page, on the page's own ground with a line under it. Nothing of it
/// floats, and it never moves.
class ToolStrip extends StatelessWidget {
  const ToolStrip({super.key, required this.child, this.padding = EdgeInsets.zero});

  /// Its height across a wide page, its line included.
  static const height = 44.0;

  final Widget child;

  /// Round its buttons, on its ground (the home indicator, a camera's side).
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final line = BorderSide(color: context.theme.colors.border);
    // The line is drawn over the ground: the buttons are as high as the strip.
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(border: Border(bottom: line)),
      child: ColoredBox(
        color: context.theme.colors.background,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// A [ToolStrip]'s button: [icon] with [name] beside it ([bare]: the icon alone), always [width] wide
/// whatever it says, never cut (smaller for a larger text size). A [door] opens a menu. [lit]: what the
/// selection already is; [tinted]: a door that says what the selection is; off without [onPress]. A
/// pointer shows [tip] (a name that isn't written, its keys).
class ToolStripButton extends StatelessWidget {
  const ToolStripButton({
    super.key,
    required this.icon,
    required this.name,
    required this.width,
    required this.onPress,
    this.bare = false,
    this.door = false,
    this.lit = false,
    this.tinted = false,
    this.ringed = false,
    this.tip,
  });

  final Widget icon;
  final String name;
  final double width;

  /// Runs it, with the button's own context (a door's menu goes under it).
  final void Function(BuildContext context)? onPress;
  final bool bare, door, lit, tinted;

  /// Where the keyboard is, going over the strip.
  final bool ringed;
  final String? tip;

  static const _fill = 34.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors, tokens = context.tokens, gap = tokens.gap, press = onPress;
    final button = FTappable(
      semanticsLabel: name,
      excludeSemantics: true,
      selected: lit || tinted,
      onPress: press == null ? null : () => press(context),
      builder: (context, variants, _) {
        final on = variants.contains(FTappableVariant.pressed) || variants.contains(FTappableVariant.hovered);
        final ink = press == null
            ? tokens.greyed
            : lit
            ? colors.primaryForeground
            : tinted
            ? tokens.link
            : colors.foreground;
        final fill = lit
            ? colors.primary
            : tinted
            ? tokens.tag
            : on
            ? colors.secondary
            : colors.secondary.withValues(alpha: 0);
        // As high as the strip under the finger, its fill smaller.
        return SizedBox(
          width: width,
          height: ToolStrip.height,
          child: Center(
            child: AnimatedContainer(
              duration: context.motion(Motion.light),
              height: _fill,
              padding: EdgeInsets.symmetric(horizontal: bare ? gap / 2 : gap),
              decoration: ShapeDecoration(
                color: fill,
                shape: RoundedSuperellipseBorder(
                  borderRadius: ToolbarMetrics.buttonRadius(context),
                  side: ringed ? BorderSide(color: tokens.ui.ring, width: 2) : BorderSide.none,
                ),
              ),
              alignment: bare ? Alignment.center : AlignmentDirectional.centerStart,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: gap * 0.75,
                  children: [
                    IconTheme.merge(
                      data: IconThemeData(color: ink, size: 18),
                      child: icon,
                    ),
                    if (!bare) Text(name, maxLines: 1, style: context.text.sm.copyWith(color: ink)),
                    if (door)
                      Icon(
                        FLucideIcons.chevronDown,
                        size: 13,
                        color: tinted || press == null ? ink : colors.mutedForeground,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    return switch (tip) {
      final tip? => toolbarTip(tip, button),
      null => button,
    };
  }
}
