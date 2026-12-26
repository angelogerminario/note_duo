import 'package:duo_ui/duo_ui.dart';
import 'package:theme_files/theme_files.dart';

// The colours Settings › Appearance lists, and how one is changed, taken back and mended.

/// The accent's key among a theme's colours. Picked on its own it is the same in light and dark.
const accentKey = 'primary';

/// The colours that make a look, by their key in a theme file, with their names in the list.
const listedColors = {
  'background': 'Page',
  'sidebar': 'Frame',
  'foreground': 'Text',
  'mutedForeground': 'Quiet Text',
  accentKey: 'Accent',
  'link': 'Links',
  'highlight': 'Highlight',
  'border': 'Lines',
};

/// The name of a theme's colour [key]: the list's, else its own in words (`sidebarAccent`: "Sidebar
/// Accent", `callout.tip`: "Tip", `chart.1`: "Chart 1").
String colorName(String key) {
  if (listedColors[key] case final name?) return name;
  final words = key.startsWith('callout.') || key.startsWith('code.') ? key.split('.').last : key;
  final spaced = words.replaceAll('.', ' ').replaceAllMapped(RegExp('(?<=[a-z])[A-Z]'), (m) => ' ${m[0]}');
  return spaced[0].toUpperCase() + spaced.substring(1);
}

/// The colours the user changed on the theme in use, in [mode].
Set<String> changedColors(ThemeOptions options, ThemeBrightness mode) => {
  if (options.accent != AccentColor.base) accentKey,
  ...options.custom.colors(mode).keys,
};

/// Those of them the panel's list has no place for: an older version's changes.
List<String> otherChanges(ThemeOptions options, ThemeBrightness mode) => [
  for (final key in ColorSlots.all)
    if (options.custom.colors(mode).containsKey(key) &&
        !listedColors.containsKey(key) &&
        !ColorSlots.callouts.contains(key) &&
        !ColorSlots.code.contains(key))
      key,
];

/// [options] with accent [accent], over one set by hand in either mode.
ThemeOptions withAccent(ThemeOptions options, AccentColor accent, [int? color]) {
  var custom = options.custom;
  for (final mode in ThemeBrightness.values) {
    custom = custom.withColor(mode, accentKey, null);
  }
  return options.copyWith(accent: accent, accentColor: color, custom: custom);
}

/// [options] with colour [key] set to [argb] in [mode] (the accent in both), or the theme's own again.
ThemeOptions withColor(ThemeOptions options, ThemeBrightness mode, String key, int? argb) {
  if (key == accentKey) {
    return withAccent(options, argb == null ? AccentColor.base : AccentColor.custom, argb);
  }
  return options.copyWith(custom: options.custom.withColor(mode, key, argb));
}

/// [colors]' [key] made readable where the user set text too close to its ground; null when it can be
/// read, or isn't text.
int? readable(String key, Map<String, int> colors) {
  final color = colors[key];
  final ground = colors[key.startsWith('code.') ? 'muted' : 'background'];
  final text =
      const {'foreground', 'mutedForeground', 'link'}.contains(key) ||
      key.startsWith('callout.') ||
      key.startsWith('code.');
  if (!text || color == null || ground == null || contrastOf(color, ground) >= 4.5) return null;
  return reach(color, [ground], 4.5);
}
