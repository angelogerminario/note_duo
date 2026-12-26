// A tab follows Appearance › Corners (internal 1041): its top corners and the feet that flow
// into the bar are round by default and square with Corners None; the strip draws its tabs at
// the theme's roundness.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/shell/tab_shape.dart';
import 'package:theme_files/theme_files.dart';

import 'support.dart';

class _Fixed extends Appearance {
  _Fixed(this.options);

  final ThemeOptions options;

  @override
  ThemeOptions build() => options;
}

void main() {
  const size = Size(160, 40);
  const shape = TabShape();
  final f = shape.foot, t = shape.top;

  test('round by default: corners cut, feet curving out', () {
    final outline = shape.outline(size);
    expect(outline.contains(Offset(f + 0.5, t + 0.5)), isFalse, reason: 'the top corner is cut');
    expect(outline.contains(Offset(f - 1, size.height - 1)), isTrue, reason: 'the foot curves out');
  });

  test('square with Corners None: the corner filled, no foot', () {
    final outline = shape.rounded(0).outline(size);
    expect(outline.contains(Offset(f + 0.5, t + 0.5)), isTrue);
    expect(outline.contains(Offset(f - 1, size.height - 1)), isFalse);
    expect(outline.contains(Offset(size.width / 2, size.height / 2)), isTrue, reason: 'the tab itself');
  });

  test('rounder than forui: the corners rounder still', () {
    final round = shape.outline(size), rounder = shape.rounded(2).outline(size);
    final point = Offset(f + shape.radius * 0.45, t + shape.radius * 0.45);
    expect(round.contains(point), isTrue);
    expect(rounder.contains(point), isFalse);
  });

  for (final (radius, round) in [(1.0, 1.0), (0.0, 0.0)]) {
    testWidgets('the strip draws its tabs at the theme’s roundness ($radius)', (tester) async {
      await pumpNoteDuo(
        tester,
        await hostWith({'Ideas.md': '# Ideas'}),
        alphaOpen(),
        size: const Size(1200, 800),
        overrides: [
          appearanceProvider.overrideWith(() => _Fixed(ThemeOptions(custom: ThemeDoc(radius: radius)))),
        ],
      );
      final shapes = {
        for (final paint in tester.widgetList<CustomPaint>(find.byType(CustomPaint)))
          if (paint.painter case TabPainter(:final shape)) shape.round,
      };
      expect(shapes, {round});
      await closeApp(tester);
    });
  }
}
