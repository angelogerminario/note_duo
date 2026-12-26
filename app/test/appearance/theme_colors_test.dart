// The colours Settings › Appearance lists: their names, what counts as changed, and one hard to read.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/appearance/theme_colors.dart';
import 'package:note_duo/design/design.dart';
import 'package:theme_files/theme_files.dart';

void main() {
  const light = ThemeBrightness.light, dark = ThemeBrightness.dark;

  test('names for people', () {
    expect(colorName('background'), 'Page');
    expect(colorName('sidebarAccent'), 'Sidebar Accent');
    expect(colorName('callout.tip'), 'Tip');
    expect(colorName('chart.1'), 'Chart 1');
  });

  test('a color is changed in its mode, the accent in both; an older version’s are listed apart', () {
    var options = withColor(const ThemeOptions(), dark, 'link', 0xFF00FF00);
    expect(changedColors(options, light), isEmpty);
    expect(changedColors(options, dark), {'link'});
    options = withColor(options, light, accentKey, 0xFF112233);
    expect(changedColors(options, dark), {'link', accentKey});
    options = withColor(options, light, 'sidebarAccent', 0xFF445566);
    expect(otherChanges(options, light), ['sidebarAccent']);
    expect(otherChanges(options, dark), isEmpty);
    options = withColor(options, light, accentKey, null);
    expect(changedColors(options, dark), {'link'});
  });

  test('an accent picked takes the place of one set by hand', () {
    const by = ThemeOptions(custom: ThemeDoc(light: {'primary': 0xFF010203}));
    expect(withAccent(by, AccentColor.green).custom.colors(light), isEmpty);
  });

  test('text too close to its ground is moved until it can be read; a ground is left', () {
    const colors = {
      'background': 0xFFFFFFFF,
      'link': 0xFFEEEEEE,
      'border': 0xFFFAFAFA,
      'foreground': 0xFF000000,
    };
    expect(contrastOf(readable('link', colors)!, 0xFFFFFFFF), greaterThanOrEqualTo(4.5));
    expect(readable('border', colors), isNull);
    expect(readable('foreground', colors), isNull);
  });
}
