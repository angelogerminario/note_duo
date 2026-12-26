import 'dart:math' as math;
import 'dart:ui';

import 'package:planner/planner.dart';
import 'cal_state.dart';

/// [month]'s weeks as the calendar shows them: the Monday its first week starts on and how many
/// weeks (4 to 6) hold its days.
({DateTime first, int rows}) monthWeeks(DateTime month) {
  final first = DateTime(month.year, month.month), last = DateTime(month.year, month.month + 1, 0);
  final monday = mondayOf(first);
  return (first: monday, rows: daysBetween(monday, last) ~/ 7 + 1);
}

/// The row of [day]'s week in [month]'s grid.
int weekRowOf(DateTime month, DateTime day) => daysBetween(monthWeeks(month).first, mondayOf(day)) ~/ 7;

/// The month a week ([monday]'s) belongs to when no day of it is picked: the one most of its days
/// are in (its Thursday's).
DateTime monthOfWeek(DateTime monday) {
  final thursday = addDays(monday, 3);
  return DateTime(thursday.year, thursday.month);
}

/// A day's tile, folded (in the strip: a phone's weekday over its number, then dots; with room
/// its weekday beside its number, nothing else: what it holds is in Week under it) and open (in the
/// month: its number in a badge, then its events and tasks as pills): the sizes, and where each
/// part stands in a tile of either size. [label] and [date] are the heights of the strip's weekday
/// and number, [labelWidth] the room of the widest weekday beside its number,
/// [least] the least height of a plain day (a finger's).
class TileSpec {
  const TileSpec({
    required this.phone,
    required this.label,
    required this.date,
    this.labelWidth = 30,
    this.least = 0,
  });

  final bool phone;
  final double label, date, labelWidth, least;

  /// Room round the tiles and between them, folded and open.
  double get stripEdge => phone ? 4 : 8;
  double get monthEdge => phone ? 2 : 4;
  double get stripGap => phone ? 6 : 8;
  double get monthGap => phone ? 3 : 4;

  // Folded.
  static const top = 9.0, dot = 5.0, dotGap = 3.0;
  static const labelGap = 4.0, besideGap = 5.0;
  double get numberTop => top + label + labelGap;
  double get itemsTop => numberTop + date + 7;
  double get stripHeight =>
      phone ? itemsTop + dot + 8 : math.max(least, math.max(badge, math.max(label, date)) + 6);

  // Open.
  double get badge => phone ? 24 : 28;
  static const badgeTop = 4.0;
  double get pill => phone ? 15 : 21;
  double get pillGap => phone ? 2 : 3;
  double get pillInset => phone ? 3 : 4;
  double get pillsTop => badgeTop + badge + 3;

  /// The pills an open tile [height] tall holds.
  int room(double height) => ((height - pillsTop + pillGap) / (pill + pillGap)).floor().clamp(0, 30);

  /// With room: the weekday's width and its left in a folded tile, the two of them in its middle
  /// (in a narrow one the weekday gives way).
  ({double left, double width}) _beside(Size s0) {
    final width = (s0.width - badge - besideGap).clamp(0.0, labelWidth);
    return (left: math.max(0, (s0.width - width - besideGap - badge) / 2), width: width);
  }

  /// The weekday in a folded tile [s0]: over the number on a phone, before it with room.
  Rect labelIn(Size s0) {
    if (phone) return Rect.fromLTWH(0, top, s0.width, label);
    final at = _beside(s0);
    return Rect.fromLTWH(at.left, (s0.height - label) / 2, at.width, label);
  }

  /// The number in a folded tile `s0` and in an open one `s1` (its badge).
  Rect numberIn(Size s0) {
    if (phone) return Rect.fromLTWH((s0.width - badge) / 2, numberTop, badge, date);
    final at = _beside(s0);
    return Rect.fromLTWH(at.left + at.width + besideGap, (s0.height - badge) / 2, badge, badge);
  }

  Rect badgeIn(Size s1) => phone
      ? Rect.fromLTWH((s1.width - badge) / 2, badgeTop, badge, badge)
      : Rect.fromLTWH(badgeTop, badgeTop, badge, badge);

  /// A phone's "+N" in an open tile: beside its number, clear of both it and the tile's edge.
  Rect moreIn(Size s1) {
    final badge = badgeIn(s1);
    return Rect.fromLTRB(badge.right + 1, badge.top, s1.width - 2, badge.bottom);
  }

  /// Item [i] of [n] as a dot under a phone's folded number.
  Rect dotIn(Size s0, int i, int n) {
    final x = s0.width / 2 + (i - (n - 1) / 2) * (dot + dotGap) - dot / 2;
    return Rect.fromLTWH(x, itemsTop, dot, dot);
  }

  /// Item [i] as a pill in an open tile.
  Rect pillIn(Size s1, int i) =>
      Rect.fromLTWH(pillInset, pillsTop + i * (pill + pillGap), s1.width - 2 * pillInset, pill);
}

/// The calendar on top's frame: [width] wide, the open month [full] tall with its weekdays'
/// [header] row; folded, the strip's tiles [pad] from its edges. Over a week's hours ([aligned]
/// 1, 0 elsewhere, between while it changes) the strip leaves the hours' [gutter] on its left
/// and reaches the right edge, so its days stand over the week's columns.
class FoldFrame {
  const FoldFrame({
    required this.width,
    required this.full,
    required this.header,
    required this.spec,
    this.pad = 4,
    this.gutter = 0,
    this.aligned = 0,
  });

  final double width, full, header, pad, gutter, aligned;
  final TileSpec spec;

  /// The strip's room on its left and right.
  double get left0 => spec.stripEdge + (gutter - spec.stripEdge) * aligned;
  double get right0 => spec.stripEdge * (1 - aligned);

  /// The box folded: a row of tiles.
  double get strip => spec.stripHeight + 2 * pad;

  /// [month]'s fold, folding onto its row [row] ([lead]: [FoldMorph.lead]).
  FoldMorph of(DateTime month, int row, {double lead = 0}) =>
      FoldMorph(this, rows: monthWeeks(month).rows, row: row, lead: lead);
}

/// The fold between the strip and the month as numbers, `t` going from 0 (the strip) to 1 (the
/// month). Every day is a tile that only changes size and place: folded, row [row]'s tiles are
/// the strip; opening, the tiles grow to the month's cells, row [row] moving down to its place
/// while the rows above come out from under the weekdays and the rows below come into the
/// growing box. The weekdays leave the tiles for the row on top.
///
/// The strip scrolls freely: folded, week [row] stands [lead] days right of its columns (left
/// when below 0), the weeks beside it in its line. Opening, the whole month slides with it, in
/// step with the fold, onto its columns ([shift]): every row a run of days, a day leaving one
/// row's end coming in at the next one's start (as text reflows), the weekdays sliding over
/// their days; every day so comes to its own cell, nothing ever crossing.
class FoldMorph {
  const FoldMorph(this.frame, {required this.rows, required this.row, this.lead = 0});

  final FoldFrame frame;
  final int rows, row;
  final double lead;

  TileSpec get spec => frame.spec;

  /// A week's height open.
  double get weekHeight => (frame.full - frame.header) / rows;

  double _lerp(double a, double b, double t) => a + (b - a) * t;

  double gap(double t) => _lerp(spec.stripGap, spec.monthGap, t);
  double left(double t) => _lerp(frame.left0, spec.monthEdge, t);
  double right(double t) => frame.width - _lerp(frame.right0, spec.monthEdge, t);
  double column(double t) => (right(t) - left(t)) / 7;

  /// From a row's top to the next's.
  double pitch(double t) => _lerp(spec.stripHeight + spec.stripGap, weekHeight, t);

  /// The top of the rows' band (under the weekdays when open).
  double gridTop(double t) => _lerp(frame.pad - spec.stripGap / 2, frame.header, t);
  double _bottom(double t) => _lerp(frame.pad - spec.stripGap / 2, 0, t);

  double rowTop(int r, double t) => gridTop(t) + (r - row * (1 - t)) * pitch(t);

  /// How many columns right of their own the days stand at [t]: [lead] folded, none open.
  double shift(double t) => lead * (1 - t);

  /// Day [j] of row [r] at [t] (0 its Monday; below 0 or past 6 the days of the rows beside it,
  /// in its run): [shift] columns along.
  Rect dayRect(int r, int j, double t) => tileRect(r, 0, t).shift(Offset((j + shift(t)) * column(t), 0));

  /// The days of a row in view at [t] ([dayRect]'s `j`, some of them the rows beside it's).
  Iterable<int> daysInView(double t) {
    final s = shift(t);
    return [for (var j = (-1 - s).floor() + 1; j < 7 - s; j++) j];
  }

  /// The box's height at [t]: row [row] and, as it opens, the others; always filled to its end.
  double heightAt(double t) => gridTop(t) + pitch(t) * (1 + (rows - 1) * t) + _bottom(t);

  Rect tileRect(int r, int c, double t) {
    final g = gap(t), w = column(t);
    return Rect.fromLTWH(left(t) + c * w + g / 2, rowTop(r, t) + g / 2, w - g, pitch(t) - g);
  }

  Size tileSize(double t) => tileRect(row, 0, t).size;

  /// The weekdays' share of the fold at [t]: they reach their row ahead of the tiles.
  static double labelsAt(double t) {
    final k = (t / 0.6).clamp(0.0, 1.0);
    return 1 - math.pow(1 - k, 3).toDouble();
  }

  /// Room round a weekday's words (they are drawn a little bigger open: never cut).
  static const labelRoom = 5.0;

  /// Weekday [c]'s place: over its day of week `row + k` in the strip's line folded, and
  /// (week [row]'s) in the row on top open. The weekdays slide as one row with the days.
  Rect labelRect(int c, double t, {int k = 0}) {
    final folded = spec.labelIn(tileSize(0)).shift(tileRect(row, c, 0).topLeft);
    final w = column(1), x = left(1) + c * w;
    final open = spec.phone
        ? Rect.fromLTWH(x, (frame.header - spec.label) / 2, w, spec.label)
        : Rect.fromLTWH(x + spec.monthGap / 2 + 8, (frame.header - spec.label) / 2, w - 8, spec.label);
    // Sideways with the days under them (they rise ahead of them).
    final slide = (7 * k + shift(t)) * column(t);
    return Rect.lerp(folded, open, labelsAt(t))!.inflate(labelRoom).shift(Offset(slide, 0));
  }

  /// Where the rows other than [row] are cut on top: under the weekdays while they pass (rows
  /// come out from under them), under the header open.
  double othersTop(double t) => math.max(gridTop(t), labelRect(0, t).bottom - labelRoom + 3);

  /// The `t` where the box is [height] tall (the finger's place in a pull).
  double tAt(double height) {
    var lo = 0.0, hi = 1.0;
    if (height <= heightAt(0)) return 0;
    if (height >= heightAt(1)) return 1;
    for (var i = 0; i < 40; i++) {
      final mid = (lo + hi) / 2;
      heightAt(mid) < height ? lo = mid : hi = mid;
    }
    return (lo + hi) / 2;
  }

  /// Points of height per unit of [t] at [t] (a finger's speed into the spring's).
  double slope(double t) {
    final a = math.max(0.0, t - 0.01), b = math.min(1.0, t + 0.01);
    return (heightAt(b) - heightAt(a)) / (b - a);
  }

  /// How open the box looks at [t]: its height from the strip's (0) to the month's (1).
  double openness(double t) => (heightAt(t) - heightAt(0)) / (heightAt(1) - heightAt(0));

  /// Where a release rests, the box [open] open ([openness]): a flick (over 400 points a
  /// second) its way, else the nearer end.
  static Fold settle(double open, double velocity) {
    if (velocity > 400) return Fold.full;
    if (velocity < -400) return Fold.strip;
    return open >= 0.5 ? Fold.full : Fold.strip;
  }
}
