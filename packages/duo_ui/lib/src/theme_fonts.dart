import 'dart:ui' show FontFeature;

import 'package:forui/forui.dart' show FTypeface;
import 'package:theme_files/theme_files.dart' show ThemeFonts;

// The fonts a theme can name (FILE_FORMATS.md "The theme document"): the device's own, forui's
// Inter, the ones bundled for the built-in themes (`assets/fonts`, SIL OFL), and the vault's
// (`.noteduo/fonts/`, `vaultFontsProvider`: a theme's from Google Fonts), each drawn under its own
// name.

/// The default theme's fonts, by their names in a theme file.
abstract final class DefaultFonts {
  /// forui's own: the app's text and a note's.
  static const sans = 'Inter';

  /// A note's text with Appearance › Note Text › Serif.
  static const serif = 'Source Serif 4';

  /// Code and logs (bundled, `assets/fonts/geist_mono`).
  static const mono = 'Geist Mono';

  /// Code shows what was typed: the mono fonts' ligatures (`=>` as one arrow) off.
  static const monoFeatures = [FontFeature.disable('liga'), FontFeature.disable('calt')];
}

/// What a font is for: the lists show sans and serif fonts for text, mono fonts for code.
enum FontKind { sans, serif, mono }

/// A font a theme can name: its `name` in the file, the Flutter `family` it draws with.
typedef ThemeFont = ({String name, String family, FontKind kind});

/// The device's own font: SF Pro on Apple devices, the platform's elsewhere (Flutter's proxy
/// name, `TextStyle.fontFamily`).
const systemFont = (name: 'System', family: 'CupertinoSystemText', kind: FontKind.sans);

/// Every font, sans first, then serif, then mono.
const themeFonts = <ThemeFont>[
  systemFont,
  (name: DefaultFonts.sans, family: FTypeface.defaultFontFamily, kind: FontKind.sans),
  (name: 'DM Sans', family: 'DM Sans', kind: FontKind.sans),
  (name: 'Outfit', family: 'Outfit', kind: FontKind.sans),
  (name: 'Libre Baskerville', family: 'Libre Baskerville', kind: FontKind.serif),
  (name: 'Lora', family: 'Lora', kind: FontKind.serif),
  (name: 'Merriweather', family: 'Merriweather', kind: FontKind.serif),
  (name: DefaultFonts.serif, family: 'Source Serif 4', kind: FontKind.serif),
  (name: DefaultFonts.mono, family: 'GeistMono', kind: FontKind.mono),
  (name: 'JetBrains Mono', family: 'JetBrains Mono', kind: FontKind.mono),
  (name: 'IBM Plex Mono', family: 'IBM Plex Mono', kind: FontKind.mono),
  (name: 'Fira Code', family: 'Fira Code', kind: FontKind.mono),
];

/// The fonts for text (the app's and a note's), and for code.
final textFonts = [
  for (final f in themeFonts)
    if (f.kind != FontKind.mono) f,
];
final codeFonts = [
  for (final f in themeFonts)
    if (f.kind == FontKind.mono) f,
];

/// The font named [name] (any case), or null.
ThemeFont? themeFont(String? name) {
  final wanted = name?.toLowerCase();
  return themeFonts.where((f) => f.name.toLowerCase() == wanted).firstOrNull;
}

/// The Flutter family for [name]: a bundled font's, else [name] itself (a vault's font, loaded
/// under its name: [availableFonts] keeps no other), else [fallback]'s.
String fontFamily(String? name, String fallback) => switch (name) {
  null || '' => themeFont(fallback)!.family,
  final name => themeFont(name)?.family ?? name,
};

/// [fonts] with only the names the app can draw: bundled ones, and the [vault]'s (spelled as
/// the vault has them); any other is left to the default.
ThemeFonts availableFonts(ThemeFonts fonts, Set<String> vault) {
  String? keep(String? name) {
    if (name == null || themeFont(name) != null) return name;
    final wanted = name.toLowerCase();
    return vault.where((f) => f.toLowerCase() == wanted).firstOrNull;
  }

  return ThemeFonts(
    app: keep(fonts.app),
    note: keep(fonts.note),
    code: keep(fonts.code),
    serif: keep(fonts.serif),
  );
}
