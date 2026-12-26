import 'package:test/test.dart';
import 'package:theme_files/theme_files.dart';

import 'theme_checks.dart';

/// Every colour of [theme] in [mode], as the app works it out.
Map<String, int> _whole(BuiltinTheme theme, ThemeBrightness mode, {ThemeContrast? contrast}) => deriveTheme(
  theme.doc.colors(mode),
  mode,
  traits: mode == ThemeBrightness.dark ? theme.dark : theme.light,
  contrast: contrast ?? ThemeContrast.normal,
  trusted: true,
).colors;

void main() {
  test('the eight built-ins, the default first; ids stay as files have them', () {
    expect(builtinThemes.map((t) => t.id), [
      defaultBuiltinId,
      'manuscript',
      'greenhouse',
      'fjord',
      'plum',
      'typewriter',
      'dusk',
      'cyberpunk',
    ]);
    expect(builtinTheme('cyberpunk')!.doc.name, 'Cyberpunk');
    expect(builtinTheme('vintage-paper'), isNull, reason: 'no longer in the app');
    for (final theme in builtinThemes) {
      expect(theme.about, isNotEmpty);
      expect(theme.doc.radius, isNotNull, reason: theme.id);
      expect(theme.doc.fonts.names, isNotEmpty, reason: theme.id);
    }
  });

  test('every built-in can be read, in both modes and at every contrast', () {
    for (final theme in builtinThemes) {
      for (final mode in ThemeBrightness.values) {
        for (final contrast in ThemeContrast.values) {
          final colors = _whole(theme, mode, contrast: contrast);
          expectReadable(colors, '${theme.id} ${mode.name} ${contrast.name}');
        }
        // What it is written as is what it shows: nothing had to be mended but Cyberpunk’s.
        final seeds = theme.doc.colors(mode), whole = _whole(theme, mode);
        for (final key in ['background', 'sidebar', 'popover', 'foreground', 'primary']) {
          expect(whole[key], seeds[key], reason: '${theme.id} ${mode.name} $key');
        }
      }
    }
  });

  test('the open tab and the page’s bar carry every theme’s accent as strongly', () {
    for (final theme in builtinThemes) {
      for (final (mode, amount) in [(ThemeBrightness.light, 0.16), (ThemeBrightness.dark, 0.30)]) {
        final colors = _whole(theme, mode);
        expect(
          colors['activeTab'],
          overColor(colors['primary']!, colors['background']!, amount),
          reason: '${theme.id} ${mode.name}',
        );
      }
    }
  });
}
