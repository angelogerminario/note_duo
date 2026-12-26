import 'dart:math' as math;

/// How wide the tabs of a strip are: [each] the same, but the one at [wide] (the open tab, whose whole
/// name shows), which is [wideWidth].
class TabWidths {
  const TabWidths({required this.count, required this.each, this.wide = -1, double? wideWidth})
    : wideWidth = wideWidth ?? each;

  /// [room] shared by [count] tabs, each between [least] and [most]; the one at [wide] gets the
  /// [needed] of its name (at most [most]) first, where an even share would cut it.
  factory TabWidths.share(
    double room, {
    required int count,
    required double least,
    required double most,
    int wide = -1,
    double needed = 0,
  }) {
    if (count == 0) return TabWidths(count: 0, each: least);
    final even = (room / count).clamp(least, most);
    final name = math.min(needed, most);
    if (wide < 0 || name <= even) return TabWidths(count: count, each: even);
    if (count == 1) return TabWidths(count: 1, each: even, wide: wide, wideWidth: name);
    final rest = ((room - name) / (count - 1)).clamp(least, most);
    return TabWidths(count: count, each: rest, wide: wide, wideWidth: name);
  }

  final int count, wide;
  final double each, wideWidth;

  double of(int index) => index == wide ? wideWidth : each;

  /// Where the tab at [index] starts; at [count], where the last one ends.
  double startOf(int index) =>
      index * each + (wide >= 0 && wide < count && index > wide ? wideWidth - each : 0);

  /// The place between the tabs nearest to [x]: before the first is 0, after the last [count].
  int nearest(double x) {
    var best = 0;
    for (var i = 1; i <= count; i++) {
      if ((startOf(i) - x).abs() < (startOf(best) - x).abs()) best = i;
    }
    return best;
  }
}
