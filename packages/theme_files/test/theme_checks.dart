import 'package:test/test.dart';
import 'package:theme_files/theme_files.dart';

/// Everything that is read in a theme's [colors] can be: the promise of the engine, for a built-in
/// and for any import.
void expectReadable(Map<String, int> colors, String name) {
  int c(String key) => colors[key]!;
  void check(String text, List<String> grounds, double want) {
    for (final ground in grounds) {
      expect(
        contrastOf(c(text), c(ground)),
        greaterThanOrEqualTo(want),
        reason: '$name: $text ${hexOfArgb(c(text))} on $ground ${hexOfArgb(c(ground))}',
      );
    }
  }

  expect(colors.keys, containsAll({...ColorSlots.all, ...ColorSlots.worked}), reason: name);
  check('foreground', ['background', 'popover', 'card', 'muted'], 7);
  check('mutedForeground', ['background', 'popover', 'card', 'muted', 'accent', 'secondary'], 4.5);
  check('faint', ['background', 'popover', 'muted'], 3);
  check('popoverForeground', ['popover'], 7);
  check('accentForeground', ['accent'], 7);
  check('secondaryForeground', ['secondary'], 7);
  check('primaryForeground', ['primary'], 4.5);
  check('destructiveForeground', ['destructive'], 4.5);
  check('link', ['background', 'popover', 'tag'], 4.5);
  check('foreground', ['highlight', 'selection'], 4.5);
  check('sidebarForeground', ['sidebar', 'frameCard'], 7);
  check('sidebarAccentForeground', ['sidebarAccent'], 7);
  check('frameMuted', ['sidebar', 'sidebarAccent', 'frameCard'], 4.5);
  check('sidebarPrimary', ['sidebar', 'sidebarAccent'], 3);
  check('ring', ['background', 'popover'], 3);
  check('barText', ['activeTab', 'idleTab'], 6);
  check('barMuted', ['activeTab', 'idleTab'], 4.5);
  check('tabMuted', ['tab', 'sidebar'], 4.5);
  for (final key in ColorSlots.code) {
    check(key, ['background', 'muted'], 4.5);
  }
  for (final key in ColorSlots.callouts) {
    if (key == 'callout.quote') continue;
    check(key, ['background', 'muted'], 4.5);
  }
}
