// A vault's picture (internal DESIGN §5 "Vault icon"): a GitHub-like
// pattern from its name, mirrored, never blank, in the vault theme's accent, in a squircle.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';

void main() {
  test('the same name gives the same pattern, mirrored left to right; other names others', () {
    final names = ['Notes', 'Work', 'Diary', 'notes', 'A', '', '日記', 'Vault 2'];
    final patterns = {for (final n in names) n: identiconCells(n)};
    for (final MapEntry(key: name, value: cells) in patterns.entries) {
      expect(identiconCells(name), cells, reason: name);
      expect(cells, hasLength(25));
      for (var row = 0; row < 5; row++) {
        for (var col = 0; col < 2; col++) {
          expect(cells[row * 5 + col], cells[row * 5 + 4 - col], reason: '$name: mirrored');
        }
      }
      expect(cells.where((c) => c).length, greaterThanOrEqualTo(5), reason: '$name: never blank');
    }
    expect({for (final p in patterns.values) p.join()}, hasLength(names.length), reason: 'all differ');
    expect(identiconCells(' Notes '), identiconCells('Notes'), reason: 'trimmed');
  });

  testWidgets('drawn in the accent on a tint of it, in a squircle', (tester) async {
    final theme = appTheme(
      const ThemeOptions(accent: AccentColor.green),
      Brightness.light,
      TargetPlatform.iOS,
    );
    await tester.pumpWidget(
      FBasicTheme(
        data: theme,
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: VaultIdenticon('Notes', size: 28)),
        ),
      ),
    );
    expect(tester.getSize(find.byType(VaultIdenticon)), const Size(28, 28));
    final box = tester.widget<DecoratedBox>(
      find.descendant(of: find.byType(VaultIdenticon), matching: find.byType(DecoratedBox)),
    );
    final shape = box.decoration as ShapeDecoration;
    expect(shape.shape, isA<RoundedSuperellipseBorder>());
    expect(
      shape.color,
      Color.alphaBlend(theme.colors.primary.withValues(alpha: 0.16), theme.colors.background),
    );
    expect(tester.takeException(), isNull);
  });
}
