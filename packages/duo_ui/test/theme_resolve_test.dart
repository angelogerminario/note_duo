// The theme on screen (internal 1029): the picked theme over the default, the accent over it,
// the user's changes over that; and a theme's CSS fonts matched to the bundled ones.
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart' show Brightness, Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:theme_files/theme_files.dart';

void main() {
  test('the picked theme over the default, the accent over it, the user’s changes over that', () {
    final options = ThemeOptions(
      theme: 'builtin:cyberpunk',
      accent: AccentColor.custom,
      accentColor: 0xFF112233,
      custom: const ThemeDoc(radius: 0),
    );
    final doc = resolveTheme(options, const VaultThemes());
    final cyberpunk = builtinTheme('cyberpunk')!.doc;
    expect(doc.light['background'], cyberpunk.light['background']);
    expect(doc.dark['background'], cyberpunk.dark['background']);
    expect(doc.light['primary'], 0xFF112233);
    expect(doc.light['primaryForeground'], 0xFFFFFFFF, reason: 'white on a dark accent');
    expect(doc.radius, 0);
    expect(doc.light['callout.tip'], isNotNull, reason: 'the default fills what the theme lacks');
    expect(doc.text.lineHeight, 1.6);
  });

  test('a vault theme by its id; one the vault no longer has is the default', () {
    const ocean = ThemeDoc(name: 'Ocean', light: {'background': 0xFF001122});
    final vault = const VaultThemes().withTheme('ocean', ocean);
    expect(resolveTheme(const ThemeOptions(theme: 'vault:ocean'), vault).light['background'], 0xFF001122);
    expect(
      resolveTheme(const ThemeOptions(theme: 'vault:gone'), vault).light,
      resolveTheme(const ThemeOptions(), vault).light,
    );
  });

  test('a built-in the app no longer has is the default, without an error', () {
    expect(resolveTheme(const ThemeOptions(theme: 'builtin:ocean-breeze'), const VaultThemes()), defaultLook);
    expect(pickedTheme('builtin:ocean-breeze', const VaultThemes()).name, 'Duo');
  });

  test('another accent takes the links, the open tab and the frame’s lit things along', () {
    final own = resolveTheme(const ThemeOptions(theme: 'builtin:cyberpunk'), const VaultThemes());
    final green = resolveTheme(
      const ThemeOptions(theme: 'builtin:cyberpunk', accent: AccentColor.green),
      const VaultThemes(),
    );
    for (final (brightness, now, before) in [
      (Brightness.light, green.light, own.light),
      (Brightness.dark, green.dark, own.dark),
    ]) {
      final color = AccentColor.green.primary(brightness)!.toARGB32();
      expect(now['primary'], color);
      for (final key in ['link', 'activeTab', 'tabEdge', 'sidebarPrimary', 'sidebarAccent', 'tag', 'ring']) {
        expect(now[key], isNot(before[key]), reason: '$brightness $key');
      }
      expect(now['background'], before['background']);
      expect(now['chart.1'], before['chart.1'], reason: 'charts keep the theme’s hues');
    }
  });

  test('a colour set by hand is drawn as it is; what is made from it follows', () {
    final own = resolveTheme(
      const ThemeOptions(
        custom: ThemeDoc(light: {'tab': 0xFF123456, 'primary': 0xFF00FF00, 'mutedForeground': 0xFFEEEEEE}),
      ),
      const VaultThemes(),
    );
    expect(own.light['tab'], 0xFF123456);
    expect(own.light['mutedForeground'], 0xFFEEEEEE, reason: 'hard to read, and still theirs');
    expect(
      own.light['tabEdge'],
      Color.alphaBlend(
        const Color(0xFF00FF00).withValues(alpha: 0.45),
        Color(own.light['background']!),
      ).toARGB32(),
    );
    expect(own.dark, defaultLook.dark, reason: 'the other mode has its own');
    expect(themeColors(own, Brightness.light).barrier, Color(own.light['overlay']!));
  });

  test('an import that can’t be read is mended when drawn, and says which colours were', () {
    const pale = ThemeDoc(light: {'background': 0xFFFFFFFF, 'foreground': 0xFFAAAAAA, 'primary': 0xFFFFEE00});
    final vault = const VaultThemes().withTheme('pale', pale);
    final read = resolveColors(const ThemeOptions(theme: 'vault:pale'), vault, ThemeBrightness.light);
    expect(read.mended, contains('foreground'));
    expect(contrastOf(read.colors['foreground']!, 0xFFFFFFFF), greaterThan(7));
    expect(vault.themes['pale'], pale, reason: 'the file’s stay');
  });

  test('changes belong to the theme they were made on, and come back with it', () {
    const text = ThemeText(size: 1.125);
    const first = ThemeOptions(
      accent: AccentColor.red,
      custom: ThemeDoc(radius: 0, text: text),
    );
    final other = first.themed('builtin:plum');
    expect((other.accent, other.custom), (AccentColor.base, const ThemeDoc(text: text)));
    expect(other.changed, isFalse, reason: 'the text’s size is the reader’s, in every theme');
    expect(other.themed(defaultThemeId), first);
    expect(ThemeOptions.fromJson(other.toJson()), other);
    expect(first.unchanged().custom, const ThemeDoc(text: text));
    final gone = first.themed('vault:x').copyWith(accent: AccentColor.blue).without('vault:x');
    expect(gone, first, reason: 'a deleted theme leaves nothing');
  });

  test('a theme kept in a file has no colour only the app works out, and looks the same read back', () {
    final kept = themeToKeep(resolveTheme(const ThemeOptions(theme: 'builtin:dusk'), const VaultThemes()));
    expect(kept.light.keys.toSet(), ColorSlots.all);
    final again = resolveTheme(
      const ThemeOptions(theme: 'vault:x'),
      const VaultThemes().withTheme('x', kept),
    );
    for (final key in ColorSlots.all) {
      expect(again.light[key], kept.light[key], reason: 'light $key');
      expect(again.dark[key], kept.dark[key], reason: 'dark $key');
    }
  });

  test('a font’s family: a bundled one’s by name, else the fallback’s', () {
    expect(fontFamily(null, 'Geist Mono'), 'GeistMono');
    expect(fontFamily('Lora', 'Geist Mono'), 'Lora');
  });

  test('the theme’s fonts: bundled ones and the vault’s; any other the default’s', () {
    const theme = ThemeDoc(
      fonts: ThemeFonts(app: 'Architects Daughter', note: 'Nope', code: 'Fira Code', serif: 'Lora'),
      darkFonts: ThemeFonts(code: 'Space Mono'),
    );
    const vault = VaultThemes({'hand': theme});
    const options = ThemeOptions(theme: 'vault:hand');
    final without = resolveTheme(options, vault);
    expect(without.fonts.app, 'Inter', reason: 'not in the vault: the default’s');
    expect(without.fonts.note, 'Inter');
    expect(without.fonts.code, 'Fira Code');
    final withFonts = resolveTheme(options, vault, fonts: {'architects daughter', 'Space Mono'});
    expect(withFonts.fonts.app, 'architects daughter', reason: 'as the vault spells it');
    expect(withFonts.fontsIn(ThemeBrightness.dark).code, 'Space Mono');
    expect(fontFamily(withFonts.fonts.app, 'Inter'), 'architects daughter', reason: 'loaded under its name');
    final serif = resolveTheme(options.copyWith(noteText: NoteText.serif), vault);
    expect(serif.fonts.note, 'Lora', reason: 'Note text › Serif: the theme’s serif');
    expect(serif.fonts.app, 'Inter');
  });
}
