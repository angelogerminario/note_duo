import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import 'cal_state.dart';
import 'day_tile.dart';
import 'fold_geometry.dart';
import 'open_tile.dart';

/// [month]'s days as tiles at [t] of the fold, folding onto week [row] ([FoldMorph]): the strip
/// (0, a week's tiles, a tap picks a day), the month (1, [taps]: its days' own taps) or the way
/// between. The rows are cut at the weekdays and at the box's end; [labels]: the weekdays too
/// (in the strip's tiles folded, in their row open; the open month's pages leave theirs to the
/// row that stays still over them). [lead]: folded, the row stands that many days off its
/// columns, the weeks beside it in its line ([FoldMorph.lead]); each day seen there travels to
/// its cell ([FoldMorph.dayRect]).
class MorphGrid extends StatelessWidget {
  const MorphGrid({
    super.key,
    required this.month,
    required this.frame,
    required this.row,
    required this.t,
    this.labels = true,
    this.taps,
    this.onPick,
    this.lead = 0,
  });

  final DateTime month;
  final FoldFrame frame;
  final int row;
  final double t;
  final bool labels;
  final OpenTaps? taps;
  final ValueChanged<DateTime>? onPick;
  final double lead;

  @override
  Widget build(BuildContext context) {
    final weeks = monthWeeks(month), m = frame.of(month, row, lead: lead), spec = frame.spec;
    final top = m.gridTop(t), others = m.othersTop(t), bottom = m.heightAt(t);
    final s0 = m.tileSize(0), s1 = m.tileSize(1);
    final tiles = <Widget>[], rest = <Widget>[];
    for (var r = 0; r < weeks.rows; r++) {
      // Only the rows that show (none is built hidden: a day is found once at rest).
      final cut = r == row ? top : others, band = m.tileRect(r, 0, t);
      if (band.bottom <= cut + 0.01 || band.top >= bottom - 0.01) continue;
      // Off its columns, a row's run takes in the days beside it (the rows beside it's).
      for (final c in m.daysInView(t)) {
        final rect = m.dayRect(r, c, t);
        if (rect.right <= 0 || rect.left >= frame.width) continue;
        final day = addDays(weeks.first, r * 7 + c);
        Widget tile({bool pressed = false, bool dropping = false, VoidCallback? dayView}) => DayTile(
          day: day,
          month: month,
          t: t,
          s0: s0,
          s1: s1,
          spec: spec,
          pressed: pressed,
          dropping: dropping,
          interactive: taps != null,
          onDayView: dayView,
        );
        final Widget child = switch ((taps, onPick)) {
          (final taps?, _) => OpenTile(
            day: day,
            month: month,
            taps: taps,
            tile: (dropping, dayView) => tile(dropping: dropping, dayView: dayView),
          ),
          // Keyed round it: forui's tappable hands its key to the one inside it too.
          (_, final pick?) => KeyedSubtree(
            key: Key('strip-day-${day.month}-${day.day}'),
            child: FTappable(
              semanticsLabel: longDay(day),
              onPress: () => pick(day),
              builder: (context, variants, _) => tile(
                pressed:
                    variants.contains(FTappableVariant.pressed) ||
                    variants.contains(FTappableVariant.hovered),
              ),
            ),
          ),
          _ => tile(),
        };
        (r == row ? tiles : rest).add(Positioned.fromRect(rect: rect, child: child));
      }
    }
    return Stack(
      children: [
        Positioned.fill(
          child: ClipRect(
            clipper: _Band(others, bottom),
            child: Stack(children: rest),
          ),
        ),
        Positioned.fill(
          child: ClipRect(
            clipper: _Band(top, bottom),
            child: Stack(children: tiles),
          ),
        ),
        if (labels) ...weekdays(context, m, t, first: addDays(weeks.first, row * 7)),
      ],
    );
  }

  /// The weekdays at [t]: in the strip's tiles folded (forui's line-calendar style), in their
  /// row over the month open. [first]: the Monday of the strip's row (the picked day's weekday on
  /// the accent; the weekdays over the days beside it in the line too, sliding along).
  static List<Widget> weekdays(BuildContext context, FoldMorph m, double t, {DateTime? first}) {
    final t1 = t.clamp(0.0, 1.0), day = CalScope.of(context).day;
    return [
      for (final k in first == null ? const [0] : const [-1, 0, 1])
        for (var c = 0; c < 7; c++)
          if (m.labelRect(c, t1, k: k) case final rect when rect.right > 0 && rect.left < m.frame.width)
            label(
              context,
              m.spec,
              rect,
              c,
              t1,
              picked: first != null && sameDay(addDays(first, k * 7 + c), day),
            ),
    ];
  }

  /// The weekdays' names, Sunday's first.
  static List<String> names(BuildContext context) =>
      (FLocalizations.of(context) ?? FDefaultLocalizations()).shortWeekDays;

  /// Weekday [c]'s name (0 Monday) in [rect] ([FoldMorph.labelRect]) at [t]: folded forui's line
  /// calendar's ([picked]: on the accent), with room muted, up to its number; open the month's header.
  static Widget label(
    BuildContext context,
    TileSpec spec,
    Rect rect,
    int c,
    double t, {
    bool picked = false,
  }) {
    final style = context.theme.lineCalendarStyle, colors = context.theme.colors;
    final along = FoldMorph.labelsAt(t);
    final open = context.text.mutedXs.medium.copyWith(height: 1);
    // In narrow columns every name is as much smaller, none cut.
    final plain = context.text.mutedSm;
    final fit = ((rect.width - 2 * FoldMorph.labelRoom) / spec.labelWidth).clamp(0.6, 1.0);
    return Positioned.fromRect(
      rect: rect,
      child: IgnorePointer(
        // With room the words keep inside the rect's own sides (without its room).
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: spec.phone ? 0 : FoldMorph.labelRoom),
          child: Align(
            alignment: spec.phone
                ? Alignment.center
                : Alignment.lerp(Alignment.centerRight, Alignment.centerLeft, along)!,
            child: Text(
              names(context)[(c + 1) % 7],
              maxLines: 1,
              softWrap: false,
              style: TextStyle.lerp(
                spec.phone
                    ? style.weekdayTextStyle.resolve({if (picked) FLineCalendarItemVariant.selected})
                    : plain.copyWith(height: 1, fontSize: plain.fontSize! * fit),
                c >= 5 ? open.copyWith(color: colors.mutedForeground.withValues(alpha: 0.7)) : open,
                along,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The rows' band: from under the weekdays to the box's end.
class _Band extends CustomClipper<Rect> {
  const _Band(this.top, this.bottom);

  final double top, bottom;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, top, size.width, bottom);

  @override
  bool shouldReclip(_Band old) => old.top != top || old.bottom != bottom;
}
