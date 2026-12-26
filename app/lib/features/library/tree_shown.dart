import 'package:flutter/widgets.dart';

/// One open or close of a tree's rows (`AnimatedTreeRows`): rows that appear or go together move on
/// one controller. Their room opens in the first half (rows coming in), or closes from a sixth of
/// the way to the last sixth (rows going: they have mostly gone by then).
class RowMotion {
  RowMotion(TickerProvider vsync, Duration duration)
    : controller = AnimationController(vsync: vsync, duration: duration) {
    opening = CurvedAnimation(
      parent: controller,
      curve: const Interval(0, 0.5, curve: Curves.easeOutCubic),
    );
    closing = CurvedAnimation(
      parent: controller,
      curve: const Interval(0.15, 0.85, curve: Curves.easeInOutCubic),
    );
  }

  final AnimationController controller;
  late final CurvedAnimation opening, closing;

  void dispose() {
    opening.dispose();
    closing.dispose();
    controller.dispose();
  }
}

/// A row on screen: its latest data and, while it moves, the [motion] it moves with (coming
/// in, or going when [leaving]), the [order]th of the rows that move the same way with it.
class ShownRow<R> {
  ShownRow(this.row, {this.motion, this.leaving = false, this.order = 0}) : gathered = const [];

  /// The room of rows that move together out of sight, empty: a folder of hundreds of files moves
  /// without building them.
  ShownRow.gathered(this.gathered)
    : row = gathered.last.row,
      motion = gathered.last.motion,
      leaving = gathered.last.leaving,
      order = gathered.last.order;

  R row;
  RowMotion? motion;
  final bool leaving;
  final int order;
  final List<ShownRow<R>> gathered;

  /// What it last looked like, and as which look (`AnimatedTreeRows.lookOf`).
  Widget? built;
  Object? look;

  bool get coming => motion != null && !leaving;

  /// How much of its room it has.
  Animation<double> get _room => switch (motion) {
    null => kAlwaysCompleteAnimation,
    final m when leaving => ReverseAnimation(m.closing),
    final m => m.opening,
  };

  /// How tall it is now, for rows [extent] tall.
  double tall(double extent) => extent * _room.value * (gathered.isEmpty ? 1 : gathered.length);
}

/// [rows] with each run of moving ones that won't be seen while they move put into one empty row. The
/// scroll view shows the list from [top] to [bottom] (its own offsets).
///
/// Rows coming in fade in once their room is nearly whole, so those below what fits then are never
/// seen; rows going are seen until about half their room is gone, so twice as many of them move.
List<ShownRow<R>> gatherUnseen<R>(
  List<ShownRow<R>> rows, {
  required double extent,
  required double top,
  required double bottom,
}) {
  final result = <ShownRow<R>>[];
  var run = <ShownRow<R>>[];
  void endRun() {
    result.addAll(run.length < 2 ? run : [ShownRow.gathered(run)]);
    run = [];
  }

  // Where a row is before the motion (without those coming) and after it (without those going), and
  // where the first that comes and the first that goes are.
  var before = 0.0, after = 0.0;
  double? firstComing, firstGoing;
  for (final s in rows) {
    var seen = true;
    if (s.coming) {
      final from = firstComing ??= after;
      seen = after + extent > top && after - from < (bottom - from) / 0.95 + extent;
    } else if (s.leaving) {
      final from = firstGoing ??= before;
      // A screen above too: a list that gets shorter than its scroll offset is scrolled back.
      seen = before + extent > 2 * top - bottom && before - from < 2 * (bottom - from);
    }
    if (!s.coming) before += extent;
    if (!s.leaving) after += extent;
    if (seen) {
      endRun();
      result.add(s);
      continue;
    }
    if (run.isNotEmpty && (run.last.motion != s.motion || run.last.leaving != s.leaving)) endRun();
    run.add(s);
  }
  endRun();
  return result;
}

/// [rows] with the gathered ones each a row again.
List<ShownRow<R>> ungathered<R>(List<ShownRow<R>> rows) => [
  for (final s in rows)
    if (s.gathered.isEmpty) s else ...s.gathered,
];
