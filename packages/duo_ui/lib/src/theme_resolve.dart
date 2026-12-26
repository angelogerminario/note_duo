import 'package:theme_files/theme_files.dart';

import 'theme_fonts.dart' show availableFonts;
import 'theme_options.dart';

// The theme on screen: the picked one, the accent over it, the user's changes over that, and
// everything else worked out from them (`deriveTheme`), so the app sees every value.

/// The app's own theme, Duo: what it sets itself, and the values a theme that lacks one takes (the
/// note's text, borders, shadow, corners and fonts).
final ThemeDoc defaultTheme = builtinThemes.first.doc.over(
  const ThemeDoc(
    radius: 1,
    border: 1,
    shadow: ThemeShadow(),
    text: ThemeText(
      size: 1,
      lineHeight: 1.6,
      headingSize: 1,
      headingWeight: 500,
      headingColor: HeadingColor.text,
    ),
  ),
);

/// The default theme whole, as [ThemeOptions]' defaults show it.
final ThemeDoc defaultLook = resolveTheme(const ThemeOptions(), const VaultThemes());

BuiltinTheme? _builtin(String id) => switch (id.split(':')) {
  ['builtin', final name] => builtinTheme(name),
  ['vault', _] => null,
  _ => builtinThemes.first,
};

/// The theme Settings › Appearance has picked, as it is written: built in, or in the vault; the
/// default when there is none by that id (a built-in the app no longer has, a theme deleted).
ThemeDoc pickedTheme(String id, VaultThemes vault) =>
    _builtin(id)?.doc ??
    switch (id.split(':')) {
      ['vault', final name] => vault.themes[name],
      _ => null,
    } ??
    builtinThemes.first.doc;

/// What a theme says of its accent: another accent picked takes these along.
const _withAccent = {
  'primaryForeground',
  'link',
  'ring',
  'sidebarPrimary',
  'sidebarPrimaryForeground',
  'sidebarRing',
  'tab',
  'activeTab',
  'tabEdge',
  'dropTarget',
  'dropZone',
  'dropZoneEdge',
};

/// Every colour on screen in [brightness] with [options], and which of the theme's own had to move
/// to be read.
DerivedColors resolveColors(ThemeOptions options, VaultThemes vault, ThemeBrightness brightness) {
  final builtin = _builtin(options.theme);
  final own = pickedTheme(options.theme, vault).colors(brightness);
  final whole = own.containsKey('background') ? own : {...builtinThemes.first.doc.colors(brightness), ...own};
  final custom = options.custom.colors(brightness);
  final accent = custom['primary'] ?? options.accentIn(brightness);
  final traits = builtin ?? (own.isEmpty ? builtinThemes.first : null);
  return deriveTheme(
    accent == null ? whole : _accented(whole, accent),
    brightness,
    exact: custom,
    traits:
        switch (brightness) {
          ThemeBrightness.light => traits?.light,
          ThemeBrightness.dark => traits?.dark,
        } ??
        const ThemeTraits(),
    contrast: options.contrast,
    // A theme this app wrote has code's colours: its grounds were worked out already.
    trusted: builtin != null || own.containsKey('code.keyword'),
  );
}

/// [colors] with [accent], and without what followed the theme's own: a frame's open row in it too.
Map<String, int> _accented(Map<String, int> colors, int accent) {
  final row = colors['sidebarAccent'];
  final loud = row != null && Oklch.of(row).c > 0.05;
  return {
    for (final MapEntry(:key, :value) in colors.entries)
      if (!_withAccent.contains(key) && !(loud && key.startsWith('sidebarAccent'))) key: value,
    'primary': accent,
  };
}

/// The whole theme to draw: [options]' theme with its accent and the user's changes, every colour
/// worked out ([resolveColors]), every other value the default's where none of them has it. Its fonts
/// are ones the app can draw (bundled, or the vault's [fonts]); with Note text › Serif, a note's is
/// the serif.
ThemeDoc resolveTheme(ThemeOptions options, VaultThemes vault, {Set<String> fonts = const {}}) {
  final whole = options.custom.over(pickedTheme(options.theme, vault)).over(defaultTheme);
  // A font the app can't draw is the default's (in dark mode: light mode's).
  ThemeFonts drawn(ThemeFonts f, ThemeFonts below) {
    final kept = availableFonts(f, fonts).over(below);
    if (options.noteText != NoteText.serif) return kept;
    return ThemeFonts(app: kept.app, note: kept.serif ?? kept.note, code: kept.code, serif: kept.serif);
  }

  return whole.copyWith(
    light: resolveColors(options, vault, ThemeBrightness.light).colors,
    dark: resolveColors(options, vault, ThemeBrightness.dark).colors,
    fonts: drawn(whole.fonts, defaultTheme.fonts),
    darkFonts: drawn(whole.darkFonts, const ThemeFonts()),
  );
}

/// [doc], a theme that is in no vault yet (one being added), as it would be on screen.
ThemeDoc themeLook(ThemeDoc doc, {Set<String> fonts = const {}}) => resolveTheme(
  const ThemeOptions(theme: 'vault:shown'),
  const VaultThemes().withTheme('shown', doc),
  fonts: fonts,
);

/// [look], a whole theme on screen, as a theme file keeps it: without what the engine only works out
/// beside the file's names.
ThemeDoc themeToKeep(ThemeDoc look) {
  Map<String, int> kept(Map<String, int> colors) => {
    for (final MapEntry(:key, :value) in colors.entries)
      if (!ColorSlots.worked.contains(key)) key: value,
  };
  return look.copyWith(light: kept(look.light), dark: kept(look.dark));
}
