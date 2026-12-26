// The terminal's cells on whole device pixels (internal 1232): box drawings join, rows of a
// colour show no seam.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/terminal/terminal_cell.dart';

void main() {
  bool whole(double x) => (x - x.roundToDouble()).abs() < 1e-9;

  test('cells are whole device pixels, rows no taller than the font\'s line, near the asked size', () {
    for (final ratio in [1.0, 1.5, 2.0, 3.0]) {
      for (var size = 9.0; size <= 20; size += 0.5) {
        final cell = terminalCell(size, ratio);
        final width = cell.fontSize * 0.6 * ratio, height = cell.fontSize * cell.height * ratio;
        expect(whole(width), isTrue, reason: '$size at $ratio: $width wide');
        expect(whole(height), isTrue, reason: '$size at $ratio: $height tall');
        // Line glyphs fill 1.32 em: a row no taller lets them reach the next one.
        expect(cell.height, lessThanOrEqualTo(1.32 + 1e-9));
        expect(cell.height, greaterThan(1.1));
        expect((cell.fontSize - size).abs(), lessThanOrEqualTo(0.5 / (0.6 * ratio) + 1e-9));
      }
    }
  });

  testWidgets('PixelAligned paints its child on a whole pixel, and taps still reach it', (tester) async {
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    var taps = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Padding(
          padding: const EdgeInsets.only(left: 10.3, top: 5.7),
          child: Align(
            alignment: Alignment.topLeft,
            child: PixelAligned(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const SizedBox(key: Key('cells'), width: 100, height: 40),
              ),
            ),
          ),
        ),
      ),
    );
    final at = tester.getTopLeft(find.byKey(const Key('cells')));
    expect(whole(at.dx * 2) && whole(at.dy * 2), isTrue, reason: '$at');
    expect((at - const Offset(10.3, 5.7)).distance, lessThan(1));
    // Near its corners it takes a tap, beside it not.
    await tester.tapAt(at + const Offset(0.5, 0.5));
    await tester.tapAt(at + const Offset(99.9, 39.9));
    await tester.tapAt(at - const Offset(0.5, 0));
    expect(taps, 2);
  });
}
