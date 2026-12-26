// The tokens (internal 1257, 1259): made once per theme on screen and kept; the frame's and
// the Terminal's colours from forui's own theme when no theme document is on screen; corners
// at the theme's roundness and text on a coloured fill.
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:theme_files/theme_files.dart';

void main() {
  testWidgets('context.tokens is made once per theme; another theme, scale or look makes new ones', (
    tester,
  ) async {
    final seen = <DuoTokens>[];
    Widget app(FThemeData theme, {double scaling = 1}) => FBasicTheme(
      data: theme,
      child: SizeScale(
        scaling: scaling,
        child: Builder(
          builder: (context) {
            seen
              ..add(context.tokens)
              ..add(context.tokens);
            return const SizedBox();
          },
        ),
      ),
    );
    final light = _theme(Brightness.light), dark = _theme(Brightness.dark);
    await tester.pumpWidget(app(light));
    expect(identical(seen[0], seen[1]), isTrue);
    await tester.pumpWidget(app(light, scaling: 1.25));
    expect(identical(seen.last, seen[0]), isFalse, reason: 'another scale');
    expect(seen.last.gap, 10);
    await tester.pumpWidget(app(dark));
    await tester.pumpAndSettle();
    expect(seen.last.isDark, isTrue);
  });

  test('without a theme document: the frame’s colours from the primary, the Terminal’s from the hues', () {
    final forui = _theme(Brightness.light);
    final tokens = DuoTokens(forui);
    final colors = forui.colors;
    expect(
      tokens.color('activeTab').toARGB32(),
      Color.alphaBlend(
        colors.primary.withValues(alpha: colors.primary.a * 0.16),
        colors.background,
      ).toARGB32(),
    );
    expect(tokens.color('terminal.blue'), tokens.named.blue);
    expect(tokens.color('nothing', fallback: const Color(0xFF010203)), const Color(0xFF010203));
    final themed = DuoTokens(forui, look: const ThemeDoc(light: {'scrim': 0x80112233}));
    expect(themed.color('scrim'), const Color(0x80112233));
    expect(themed.color('tab'), tokens.color('tab'), reason: 'what the look lacks is still made');
  });

  test('cornerAt follows Corners but not Size; onFill is readable on light and dark fills', () {
    final forui = _theme(Brightness.light);
    final plain = DuoTokens(forui, scaling: 1.25);
    expect(plain.cornerAt(4), const Radius.circular(4), reason: 'the Size option leaves it');
    expect(plain.corner(4), const Radius.circular(5), reason: 'unlike corner');
    expect(DuoTokens(forui, look: const ThemeDoc(radius: 0)).cornerAt(4), Radius.zero);
    expect(DuoTokens(forui, look: const ThemeDoc(radius: 2)).cornerAt(4), const Radius.circular(8));
    expect(plain.onFill(const Color(0xFFFFCC00)).computeLuminance(), lessThan(0.1), reason: 'yellow');
    expect(plain.onFill(const Color(0xFF1E40AF)), const Color(0xFFFFFFFF), reason: 'dark blue');
  });
}

FThemeData _theme(Brightness brightness) =>
    appTheme(const ThemeOptions(), brightness, TargetPlatform.android);
