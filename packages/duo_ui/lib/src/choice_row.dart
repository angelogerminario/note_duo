import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'appear.dart';
import 'text_styles.dart';
import 'tokens.dart';

/// A row's head: its name, and the chosen value's at the end, turning over as it changes.
class _Head extends StatelessWidget {
  const _Head({required this.icon, required this.title, required this.value});

  final IconData? icon;
  final String title, value;

  @override
  Widget build(BuildContext context) {
    // As forui draws a tile's icon and title: these rows sit between tiles.
    final style = context.theme.tileGroupStyle.tileStyles.base.contentStyle;
    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          if (icon case final icon?)
            Padding(
              padding: EdgeInsetsDirectional.only(end: style.prefixIconSpacing),
              child: IconTheme(data: style.prefixIconStyle.base, child: Icon(icon)),
            ),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style.titleTextStyle.base,
            ),
          ),
          // The choices say it themselves to a screen reader.
          if (value.isNotEmpty)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * 0.6),
              child: ExcludeSemantics(
                child: FadeNew(
                  child: Text(
                    value,
                    key: ValueKey(value),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.mutedSm,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A row of choices shown all at once: under its [title], or where the row is wide
/// (Settings in a window) at its end, on one line with it.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    super.key,
    this.icon,
    required this.title,
    required this.value,
    required this.gap,
    this.inset = 0,
    required this.choices,
  });

  final IconData? icon;

  /// Its name, and the chosen value's (empty where the choices are words themselves).
  final String title, value;

  /// Between the head and the choices under it.
  final double gap;

  /// Room the choices under it bring themselves at their bottom, taken off the row's.
  final double inset;

  /// The choices, given the row's width; `beside`: at the title's end, as wide as they need.
  final Widget Function(BuildContext context, double width, {required bool beside}) choices;

  /// The least a row is across to have them beside its name, times the text's and the app's scale.
  static const _wide = 420.0;

  /// How much larger than usual the device's text is; 1 for smaller.
  static double textScaleOf(BuildContext context) =>
      math.max(1, MediaQuery.textScalerOf(context).scale(16) / 16);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // In very large text the name takes the line: the picked choice's ring says the value.
      final shown = textScaleOf(context) > 2 ? '' : value;
      final head = _Head(icon: icon, title: title, value: shown);
      final beside = box.maxWidth >= _wide * textScaleOf(context) * context.tokens.scaling;
      final own = context.theme.tileGroupStyle.tileStyles.base.rawContentStyle.padding.resolve(
        Directionality.of(context),
      );
      if (!beside) {
        return FTile.raw(
          style: _padded(own.copyWith(bottom: own.bottom - inset)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: [
              head,
              LayoutBuilder(builder: (context, box) => choices(context, box.maxWidth, beside: false)),
            ],
          ),
        );
      }
      // The choices are taller than a row's words: less room over and under them.
      final air = own.top / 2;
      return FTile.raw(
        style: _padded(own.copyWith(top: air, bottom: air)),
        child: Row(
          spacing: context.tokens.gap * 1.5,
          children: [
            Expanded(child: head),
            choices(context, box.maxWidth, beside: true),
          ],
        ),
      );
    },
  );
}

FItemStyleDelta _padded(EdgeInsets padding) => .delta(rawContentStyle: .delta(padding: .value(padding)));
