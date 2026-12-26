import 'package:duo_ui/duo_ui.dart';
import 'package:theme_files/theme_files.dart';

// The values Appearance offers for a theme's numbers (internal 1026): a few named steps each. A theme file may hold any value in range; it shows as its number.

/// A value of a theme's and its name in the list.
typedef Step<T> = (T value, String label);

/// Corners, times forui's (1 = shadcn/ui's 0.625rem, 10 pt on a field).
const roundnessSteps = <Step<double>>[
  (0, 'None'),
  (0.5, 'Small'),
  (1, 'Default'),
  (1.5, 'Large'),
  (2, 'Extra Large'),
];

/// A note's text size, times the body's (16 on the Mac, 18 with touch sizes).
const noteSizeSteps = <Step<double>>[
  (0.875, 'Small'),
  (1, 'Default'),
  (1.125, 'Large'),
  (1.25, 'Extra Large'),
];

/// A note's line height, times its text size.
const lineSpacingSteps = <Step<double>>[
  (1.3, 'Compact'),
  (1.45, 'Snug'),
  (1.6, 'Default'),
  (1.8, 'Relaxed'),
  (2, 'Loose'),
];

/// The values of [steps], with [value] among them when a theme holds another: a number in its place,
/// anything else last.
List<T> stepValues<T>(List<Step<T>> steps, T value) {
  final values = [for (final (v, _) in steps) v];
  if (values.contains(value)) return values;
  final after = value is num ? values.indexWhere((v) => v is num && v > value) : -1;
  return values..insert(after < 0 ? values.length : after, value);
}

/// [value]'s name in [steps], or the value itself ("1.25×" for a number, "Custom").
String stepLabel<T>(List<Step<T>> steps, T value) {
  for (final (v, label) in steps) {
    if (v == value) return label;
  }
  return switch (value) {
    final double d => '${d.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}×',
    final int i => '$i',
    _ => 'Custom',
  };
}

/// A theme to pick: its id (`appearance.json`'s `theme`), its name, what a built-in one is like, and
/// its document.
typedef ThemeEntry = ({String id, String name, String about, ThemeDoc doc});

/// The built-ins, the default first, then [vault]'s by name: an order that stays as themes are picked.
List<ThemeEntry> themeEntries(VaultThemes vault) => [
  for (final b in builtinThemes)
    (
      id: b.id == defaultBuiltinId ? defaultThemeId : 'builtin:${b.id}',
      name: b.doc.name ?? b.id,
      about: b.about,
      doc: b.doc,
    ),
  for (final MapEntry(:key, :value)
      in vault.themes.entries.toList()..sort(
        (a, b) => (a.value.name ?? a.key).toLowerCase().compareTo((b.value.name ?? b.key).toLowerCase()),
      ))
    (id: 'vault:$key', name: value.name ?? key, about: '', doc: value),
];
