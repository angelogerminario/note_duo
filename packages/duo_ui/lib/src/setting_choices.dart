import 'dart:math' as math;

import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'choice_row.dart';
import 'motion.dart';
import 'picked_ring.dart';
import 'theme_motion.dart';
import 'tokens.dart';
import 'touch.dart';

// Settings rows that show all their choices at once (Appearance): colours as dots, a few steps as
// a segmented bar of words or small pictures, under the row's name or, in a wide row, at its end.

/// A row that picks one of a few colours, each a dot (an accent, a theme's greys): the chosen one
/// ringed in its own colour, its [label] at the row's end. [color] null: no colour of its own yet,
/// [icon] on a plain dot (a colour to pick by hand). A light one has a hairline, to show on a
/// light row. [own], the first value, isn't a colour of the list but the theme's: a palette on its
/// dot and a thin line after it say so. The dots stand on one line, closer where there is less
/// room, and wrap into even rows only where they can't. Keys: [id], `<id>-<index>` on each.
class SwatchChoice<T> extends StatelessWidget with FTileMixin {
  const SwatchChoice({
    super.key,
    required this.id,
    this.icon,
    required this.title,
    required this.value,
    required this.values,
    required this.label,
    required this.color,
    this.mark,
    this.own,
    required this.onChanged,
  });

  final String id;
  final IconData? icon;
  final String title;
  final T value;
  final List<T> values;
  final String Function(T) label;
  final Color? Function(T) color;

  /// The first value, when it is the theme's own colour; null: every dot is one of the list.
  final T? own;

  /// An icon on a dot (the colour picked by hand); null: none.
  final IconData? Function(T)? mark;

  /// A value tapped, the chosen one again too when it has a [mark] (to pick its colour again).
  final ValueChanged<T> onChanged;

  /// A dot's room, for a finger; the least across to keep them all on one line (as tall always),
  /// for a finger and for a mouse.
  static const _room = 44.0, _leastTouch = 32.0, _least = 24.0;

  /// A dot's room at the row's end, for a finger and for a mouse.
  static const _besideTouch = 36.0, _beside = 30.0;

  @override
  Widget build(BuildContext context) => ChoiceRow(
    key: Key(id),
    icon: icon,
    title: title,
    value: label(value),
    gap: 0,
    inset: (_room - _whole) / 2,
    choices: (context, width, {required beside}) {
      final touch = context.isTouch;
      if (beside) {
        final across = touch ? _besideTouch : _beside;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: _dots(context, across, touch ? _room : _whole + 4),
        );
      }
      final line = own == null ? 0.0 : _line;
      final across = ((width - line) / values.length).floorToDouble().clamp(
        touch ? _leastTouch : _least,
        _room,
      );
      // Even rows where one line is too narrow: nine dots with room for seven are five and
      // four, across the whole row; no further apart than half a dot where there is more.
      final fit = ((width - line) / across + 0.01).floor().clamp(1, values.length);
      final rows = (values.length / fit).ceil();
      final columns = (values.length / rows).ceil();
      final spare = width - line - columns * across;
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: columns == 1 ? 0 : (spare / columns).floorToDouble().clamp(0.0, _room / 2),
        children: _dots(context, across, _room),
      );
    },
  );

  /// The dots, each [across] wide and [height] tall; the theme's own with its line.
  List<Widget> _dots(BuildContext context, double across, double height) => [
    for (final (i, v) in values.indexed)
      if (v == own)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: across, height: height, child: _dot(context, i, v, across)),
            SizedBox(
              width: _line,
              height: _side,
              child: Center(
                child: SizedBox(
                  key: Key('$id-line'),
                  width: 1,
                  height: _side,
                  child: ColoredBox(color: context.theme.colors.border),
                ),
              ),
            ),
          ],
        )
      else
        SizedBox(width: across, height: height, child: _dot(context, i, v, across)),
  ];

  /// A dot, the ring round it, and the room of the line after the theme's own.
  static const _side = 24.0, _ring = 3.0, _line = 9.0, _whole = _side + _ring * 2;

  Widget _dot(BuildContext context, int index, T v, double across) {
    final colors = context.theme.colors;
    final picked = v == value;
    final fill = color(v);
    final mark = this.mark?.call(v);
    final glyph = v == own ? FLucideIcons.palette : mark;
    final whole = math.min(_whole, across);
    return FTappable(
      key: Key('$id-$index'),
      semanticsLabel: '$title, ${label(v)}',
      semanticsInMutuallyExclusiveGroup: true,
      selected: picked,
      onPress: () => pickWithTap(context, picked && mark == null ? null : () => onChanged(v)),
      child: Center(
        child: AnimatedContainer(
          duration: context.motion(Motion.light),
          curve: Curves.easeOut,
          width: whole,
          height: whole,
          padding: const EdgeInsets.all(_ring + 1.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: picked ? (fill ?? colors.foreground) : (fill ?? colors.foreground).withValues(alpha: 0),
              width: 2,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fill ?? colors.secondary,
              border: Border.all(color: colors.foreground.withValues(alpha: 0.12)),
            ),
            child: glyph == null
                ? null
                : Icon(
                    glyph,
                    size: 12,
                    color: fill == null ? colors.secondaryForeground : context.tokens.onFill(fill),
                  ),
          ),
        ),
      ),
    );
  }
}

/// A row that picks one of a few steps from forui's segmented bar, each step drawn as [picture]
/// (a corner, an A of its size) or its [label] as text; the chosen one's [label] at the row's end.
/// Keys: [id], `<id>-<index>` on each step.
class SegmentChoice<T> extends StatelessWidget with FTileMixin {
  const SegmentChoice({
    super.key,
    required this.id,
    this.icon,
    required this.title,
    required this.value,
    required this.values,
    required this.label,
    this.picture,
    required this.onChanged,
  });

  final String id;
  final IconData? icon;
  final String title;
  final T value;
  final List<T> values;
  final String Function(T) label;
  final Widget Function(T)? picture;
  final ValueChanged<T> onChanged;

  /// A step's room at the row's end: a picture, a short word, a word.
  static const _picture = 48.0, _short = 58.0, _word = 80.0;

  @override
  Widget build(BuildContext context) => ChoiceRow(
    key: Key(id),
    icon: icon,
    title: title,
    value: picture == null ? '' : label(value),
    gap: context.tokens.gap,
    choices: (context, width, {required beside}) {
      final bar = SegmentBar<T>(
        id: id,
        title: title,
        value: value,
        values: values,
        label: label,
        picture: picture,
        onChanged: onChanged,
      );
      if (!beside) return bar;
      final step = picture != null
          ? _picture
          : values.every((v) => label(v).length <= 4)
          ? _short
          : _word;
      final needs = values.length * step * ChoiceRow.textScaleOf(context) * context.tokens.scaling;
      return SizedBox(width: math.min(needs, width * 0.65), child: bar);
    },
  );
}

/// One of a few steps from forui's segmented bar, on its own (Appearance's mode) or in a
/// [SegmentChoice]'s row: each drawn as [picture] or its [label] as text. [title] says to a screen
/// reader what they are steps of. Keys: `<id>-<index>` on each step.
class SegmentBar<T> extends StatelessWidget {
  const SegmentBar({
    super.key,
    required this.id,
    required this.title,
    required this.value,
    required this.values,
    required this.label,
    this.picture,
    required this.onChanged,
  });

  final String id, title;
  final T value;
  final List<T> values;
  final String Function(T) label;
  final Widget Function(T)? picture;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final chosen = values.indexOf(value);
    return FTabs(
      // Another number of steps (a theme's own value among them): tabs of their own.
      key: ValueKey(values.length),
      // Lower with a pointer, where nothing needs a finger's room.
      style: context.isTouch
          ? const .delta(spacing: 0)
          : .delta(
              spacing: 0,
              minHeight: 26 * context.tokens.scaling,
              padding: const .value(EdgeInsets.all(3)),
            ),
      control: .lifted(
        motion: tabsMotion,
        index: chosen < 0 ? 0 : chosen,
        onChange: (i) => pickWithTap(context, i == chosen ? null : () => onChanged(values[i])),
      ),
      children: [
        for (final (i, v) in values.indexed)
          FTabEntry(
            label: Semantics(
              label: '$title, ${label(v)}',
              excludeSemantics: true,
              child: KeyedSubtree(
                key: Key('$id-$i'),
                child: _StepLabel(
                  picture?.call(v) ?? Text(label(v), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
            child: const SizedBox.shrink(),
          ),
      ],
    );
  }
}

/// A step's words or picture, into the bar's own room beside them where they need it (a narrow panel): forui's
/// tabs leave 16 on both sides.
class _StepLabel extends StatelessWidget {
  const _StepLabel(this.child);

  final Widget child;

  static const _spare = 24.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) =>
        OverflowBox(fit: OverflowBoxFit.deferToChild, maxWidth: box.maxWidth + _spare, child: child),
  );
}
