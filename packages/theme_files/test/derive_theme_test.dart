import 'package:test/test.dart';
import 'package:theme_files/theme_files.dart';

import 'theme_checks.dart';

const _light = ThemeBrightness.light, _dark = ThemeBrightness.dark;

/// Imports as people bring them, the ones that broke the app among them.
const _odd = <String, Map<String, int>>{
  'nothing': {},
  'only a page': {'background': 0xFFF5E8C7},
  'pale on pale': {
    'background': 0xFFFFFFFF,
    'foreground': 0xFFCCCCCC,
    'mutedForeground': 0xFFEEEEEE,
    'primary': 0xFFFFFF99,
    'primaryForeground': 0xFFFFFFFF,
  },
  'loud accent, white on it': {
    'background': 0xFFFFFFFF,
    'foreground': 0xFF111111,
    'primary': 0xFFFF3D00,
    'accent': 0xFFFF3D00,
    'accentForeground': 0xFFFFFFFF,
    'secondary': 0xFFFFE600,
    'secondaryForeground': 0xFF111111,
    'sidebar': 0xFFFFFFFF,
    'sidebarAccent': 0xFF00FFCC,
    'sidebarAccentForeground': 0xFFFFFFFF,
  },
  'mid grey': {'background': 0xFF808080, 'foreground': 0xFF808080, 'primary': 0xFF808080},
  'black': {'background': 0xFF000000, 'foreground': 0xFFFFFFFF, 'primary': 0xFF0000FF},
  'see-through lines': {
    'background': 0xFF0A0A0A,
    'foreground': 0xFFFAFAFA,
    'primary': 0xFFE5E5E5,
    'border': 0x1AFFFFFF,
    'input': 0x26FFFFFF,
  },
  'red page': {'background': 0xFFAA0000, 'foreground': 0xFFFFEEEE, 'primary': 0xFFFFCC00},
};

void main() {
  for (final MapEntry(key: name, value: given) in _odd.entries) {
    // No colour reads at 7 on a mid grey's shades: the engine still answers.
    test('an import that is $name can be read', () {
      for (final mode in ThemeBrightness.values) {
        final colors = deriveTheme(given, mode).colors;
        if (name == 'mid grey') {
          expect(contrastOf(colors['foreground']!, colors['background']!), greaterThan(4.5));
        } else {
          expectReadable(colors, '$name, ${mode.name}');
        }
      }
    });
  }

  test('what an import says is kept where it can be used', () {
    final d = deriveTheme({
      'background': 0xFFF5F1E6,
      'foreground': 0xFF4A3F35,
      'primary': 0xFF7A4A20,
      'border': 0xFFDBD0BA,
      'muted': 0xFFECE5D8,
    }, _light);
    expect(d.colors['background'], 0xFFF5F1E6);
    expect(d.colors['primary'], 0xFF7A4A20);
    expect(d.colors['border'], 0xFFDBD0BA);
    expect(d.colors['muted'], 0xFFECE5D8);
  });

  test('a loud secondary or accent is no quiet ground', () {
    final d = deriveTheme(_odd['loud accent, white on it']!, _light);
    for (final key in ['accent', 'secondary', 'sidebarAccent']) {
      expect(Oklch.of(d.colors[key]!).c, lessThan(0.04), reason: key);
    }
  });

  test('says which colours it moved, and none it didn’t', () {
    expect(deriveTheme(_odd['pale on pale']!, _light).mended, {
      'foreground',
      'mutedForeground',
      'primaryForeground',
    });
    expect(
      deriveTheme({'background': 0xFFFFFFFF, 'foreground': 0xFF111111, 'primary': 0xFF1144AA}, _light).mended,
      isEmpty,
    );
  });

  test('a colour set by hand stays, readable or not, and the rest follows it', () {
    final d = deriveTheme(
      {'background': 0xFFFFFFFF, 'foreground': 0xFF111111, 'primary': 0xFF1144AA},
      _light,
      exact: {'mutedForeground': 0xFFEEEEEE, 'background': 0xFF20242C},
    );
    expect(d.colors['mutedForeground'], 0xFFEEEEEE);
    expect(d.colors['background'], 0xFF20242C);
    expect(contrastOf(d.colors['foreground']!, 0xFF20242C), greaterThanOrEqualTo(7));
    expect(d.mended, isNot(contains('mutedForeground')));
  });

  test('worked out again from its own colours, a theme stays as it is', () {
    for (final mode in ThemeBrightness.values) {
      final once = deriveTheme({'background': 0xFFEFF4F7, 'primary': 0xFF0E6E80}, mode).colors;
      final written = {
        for (final e in once.entries)
          if (ColorSlots.all.contains(e.key)) e.key: e.value,
      };
      final twice = deriveTheme(written, mode, trusted: true);
      expect(twice.mended, isEmpty);
      expect(
        {for (final k in written.keys) k: hexOfArgb(twice.colors[k]!)},
        {for (final e in written.entries) e.key: hexOfArgb(e.value)},
      );
    }
  });

  test('the frame is off the page, or a line parts them', () {
    for (final mode in ThemeBrightness.values) {
      for (final given in _odd.values) {
        final c = deriveTheme(given, mode).colors;
        final apart = (Oklch.of(c['sidebar']!).l - Oklch.of(c['background']!).l).abs();
        expect(apart >= 0.02 || contrastOf(c['sidebarBorder']!, c['sidebar']!) > 1.1, isTrue);
      }
    }
  });

  test('contrast: soft is nearer the page, high further, both readable', () {
    double text(ThemeContrast contrast, String key) {
      final c = deriveTheme(const {}, _dark, contrast: contrast).colors;
      return contrastOf(c[key]!, c['background']!);
    }

    for (final key in ['foreground', 'border']) {
      expect(text(ThemeContrast.soft, key), lessThan(text(ThemeContrast.normal, key)));
    }
    expect(text(ThemeContrast.high, 'foreground'), greaterThanOrEqualTo(12));
    expect(text(ThemeContrast.high, 'mutedForeground'), greaterThanOrEqualTo(7));
    expect(text(ThemeContrast.high, 'border'), greaterThan(text(ThemeContrast.normal, 'border')));
    expect(text(ThemeContrast.soft, 'foreground'), greaterThanOrEqualTo(7));
  });

  test('the bar is the accent over the page as strongly as ever, unless the theme says', () {
    final c = deriveTheme({'background': 0xFFFFFFFF, 'primary': 0xFF2F5FD0}, _light).colors;
    expect(c['activeTab'], overColor(0xFF2F5FD0, 0xFFFFFFFF, 0.16));
  });
}
