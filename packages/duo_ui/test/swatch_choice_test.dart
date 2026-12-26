// A row of colours (SwatchChoice): on one line where a finger, or a mouse, still hits each dot;
// the theme's own first, a thin line after it; even rows where one line is too narrow.
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Future<List<Rect>> _dots(
  WidgetTester tester,
  double width, {
  TargetPlatform platform = TargetPlatform.iOS,
  ValueChanged<AccentColor>? onChanged,
}) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(),
        child: FBasicTheme(
          data: appTheme(const ThemeOptions(), Brightness.light, platform),
          platform: platform == TargetPlatform.iOS ? .iOS : .macOS,
          child: SingleChildScrollView(
            child: Center(
              child: SizedBox(
                width: width,
                child: SettingsSection(
                  children: [
                    SwatchChoice<AccentColor>(
                      id: 'dots',
                      title: 'Accent',
                      value: AccentColor.base,
                      values: AccentColor.values,
                      own: AccentColor.base,
                      label: (a) => a.label,
                      color: (a) => a.primary(Brightness.light),
                      onChanged: onChanged ?? (_) {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return [for (final a in AccentColor.values) tester.getRect(find.byKey(Key('dots-${a.index}')))];
}

void main() {
  testWidgets('one line on a phone and in a narrow column with a mouse, none over another', (tester) async {
    for (final (width, platform) in [
      (353.0, TargetPlatform.iOS),
      (290.0, TargetPlatform.macOS),
      (640.0, TargetPlatform.iOS),
    ]) {
      final dots = await _dots(tester, width, platform: platform);
      expect({for (final d in dots) d.top}, hasLength(1), reason: '$platform $width');
      for (var i = 1; i < dots.length; i++) {
        expect(dots[i].left, greaterThanOrEqualTo(dots[i - 1].right));
      }
      final line = tester.getRect(find.byKey(const Key('dots-line')));
      expect(line.left, greaterThanOrEqualTo(dots[0].right));
      expect(line.right, lessThanOrEqualTo(dots[1].left));
    }
  });

  testWidgets('too narrow for one line: even rows; every dot still picks its colour', (tester) async {
    final picked = <AccentColor>[];
    final dots = await _dots(tester, 250, onChanged: picked.add);
    expect({for (final d in dots) d.top}, hasLength(2));
    for (final a in AccentColor.values.skip(1)) {
      await tester.tap(find.byKey(Key('dots-${a.index}')));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(picked, AccentColor.values.skip(1));
  });

  testWidgets('a wide row has its dots beside the name, a narrow one under it', (tester) async {
    for (final (width, platform, beside) in [
      (353.0, TargetPlatform.iOS, false),
      (700.0, TargetPlatform.iOS, true),
      (300.0, TargetPlatform.macOS, false),
      (560.0, TargetPlatform.macOS, true),
    ]) {
      final dots = await _dots(tester, width, platform: platform);
      final name = tester.getRect(find.text('Accent'));
      expect(dots.first.top < name.bottom, beside, reason: '$platform $width');
      expect(dots.first.left > name.left + name.width / 2, beside, reason: '$platform $width');
    }
  });
}
