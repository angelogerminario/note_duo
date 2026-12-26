// The Terminal's colours (internal 1256): its sixteen from the theme's `terminal.*`, the theme's
// hues by default; its text and page the app's.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/features/terminal/terminal_panel.dart' show terminalTheme;
import 'package:theme_files/theme_files.dart';

void main() {
  test('the theme’s sixteen colours; its hues where it has none', () {
    const options = ThemeOptions();
    final look = resolveTheme(
      options.copyWith(custom: const ThemeDoc(dark: {'terminal.red': 0xFFFF0000})),
      const VaultThemes(),
    );
    final dark = terminalTheme(
      DuoTokens(appTheme(options, Brightness.dark, TargetPlatform.macOS, doc: look), look: look),
    );
    expect(dark.red, const Color(0xFFFF0000));
    expect(dark.green, Color(look.dark['hue.green']!));
    expect(dark.brightWhite, const Color(0xFFFFFFFF));
    final light = terminalTheme(
      DuoTokens(appTheme(options, Brightness.light, TargetPlatform.macOS, doc: look), look: look),
    );
    expect(light.red, Color(look.light['hue.red']!), reason: 'set for dark mode only');
    expect(light.background, Color(look.light['background']!));
  });
}
