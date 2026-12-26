import 'package:test/test.dart';
import 'package:theme_files/theme_files.dart';

void main() {
  test('a colour goes to OKLCH and back unchanged', () {
    for (final c in [0xFF000000, 0xFFFFFFFF, 0xFF2F5FD0, 0xFFFF00C8, 0xFF111111, 0xFFF5F1E6]) {
      expect(hexOfArgb(Oklch.of(c).toArgb()), hexOfArgb(c));
    }
  });

  test('a colour outside sRGB keeps its lightness and hue and gives up chroma', () {
    final c = Oklch.of(const Oklch(0.7, 0.4, 150).toArgb());
    expect(c.l, closeTo(0.7, 0.01));
    expect(c.h, closeTo(150, 3));
    expect(c.c, lessThan(0.3));
  });

  test('contrast is WCAG’s', () {
    expect(contrastOf(0xFFFFFFFF, 0xFF000000), closeTo(21, 0.01));
    expect(contrastOf(0xFF777777, 0xFFFFFFFF), closeTo(4.48, 0.01));
  });

  test('reach leaves what can be read, moves only the lightness of what can’t', () {
    expect(reach(0xFF1B1F27, [0xFFFFFFFF], 4.5), 0xFF1B1F27);
    final moved = reach(0xFFFF9900, [0xFFFFFFFF], 4.5);
    expect(contrastOf(moved, 0xFFFFFFFF), inInclusiveRange(4.5, 4.7));
    expect(Oklch.of(moved).h, closeTo(Oklch.of(0xFFFF9900).h, 4));
  });

  test('reach goes the other way where the near one ends', () {
    // Mid grey: 7 to 1 is only possible in black.
    final c = reach(0xFFAAAAAA, [0xFF999999], 7);
    expect(contrastOf(c, 0xFF999999), greaterThanOrEqualTo(7));
  });

  test('ink on a fill can always be read', () {
    for (var r = 0; r < 256; r += 51) {
      for (var g = 0; g < 256; g += 51) {
        for (var b = 0; b < 256; b += 51) {
          final fill = 0xFF000000 | r << 16 | g << 8 | b;
          expect(contrastOf(inkOn(fill), fill), greaterThanOrEqualTo(4.5), reason: hexOfArgb(fill));
        }
      }
    }
  });
}
