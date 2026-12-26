// The widths of a strip's tabs: even, the open one as wide as its name needs.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/shell/tab_widths.dart';

void main() {
  TabWidths share(double room, int count, {int wide = 0, double needed = 180}) =>
      TabWidths.share(room, count: count, least: 100, most: 200, wide: wide, needed: needed);

  test('with room all are the same', () {
    final widths = share(600, 3);
    expect([for (var i = 0; i < 3; i++) widths.of(i)], [200, 200, 200]);
    expect([for (var i = 0; i <= 3; i++) widths.startOf(i)], [0, 200, 400, 600]);
  });

  test('without, the open one keeps its name and the others share the rest', () {
    final widths = share(600, 5, wide: 1);
    expect([for (var i = 0; i < 5; i++) widths.of(i)], [105, 180, 105, 105, 105]);
    expect([for (var i = 0; i <= 5; i++) widths.startOf(i)], [0, 105, 285, 390, 495, 600]);
    expect(share(600, 20).startOf(20), greaterThan(600), reason: 'at the least width the strip scrolls');
    expect(share(600, 5, needed: 900).of(0), 200, reason: 'never over the most');
    expect(share(150, 1).of(0), 180);
    expect(share(600, 5, wide: -1).of(0), 120, reason: 'none open');
  });

  test('a drop goes to the nearest place between the tabs, the wide one counted', () {
    final widths = share(600, 5, wide: 1);
    expect(
      [
        for (final x in [-20.0, 40.0, 100.0, 190.0, 200.0, 440.0, 900.0]) widths.nearest(x),
      ],
      [0, 0, 1, 1, 2, 3, 5],
    );
  });
}
