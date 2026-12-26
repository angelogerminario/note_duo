import 'package:test/test.dart';
import 'package:theme_files/theme_files.dart';

void main() {
  const full = ThemeDoc(
    name: 'Paper',
    source: 'https://example.com/paper.theme.json',
    light: {'background': 0xFFF5F1E6, 'highlight': 0x80EAB308, 'callout.warning': 0xFFEA580C},
    dark: {'background': 0xFF2D2621, 'canvas.1': 0xFFF87171},
    radius: 0.4,
    border: 1.5,
    shadow: ThemeShadow(opacity: 0.12, blur: 8, spread: -1, y: 2),
    fonts: ThemeFonts(app: 'Libre Baskerville', note: 'Lora', code: 'IBM Plex Mono'),
    text: ThemeText(
      size: 1.1,
      lineHeight: 1.8,
      headingSize: 0.9,
      headingWeight: 700,
      headingColor: HeadingColor.accent,
    ),
  );

  test('a whole theme round-trips through JSON', () {
    expect(ThemeDoc.fromJson(full.toJson()), full);
    expect(full.toJson()['light'], {
      'background': '#F5F1E6',
      'highlight': '#EAB30880',
      'callout.warning': '#EA580C',
    });
    expect(full.toJson()['shadow'], {
      'blur': 8.0,
      'color': '#000000',
      'opacity': 0.12,
      'spread': -1.0,
      'x': 0.0,
      'y': 2.0,
    });
  });

  test('a partial one writes only what it sets; no shadow is "none"', () {
    const part = ThemeDoc(
      light: {'primary': 0xFF0EA5E9},
      shadow: ThemeShadow.none,
      text: ThemeText(lineHeight: 1.8),
    );
    expect(part.toJson(), {
      'light': {'primary': '#0EA5E9'},
      'shadow': 'none',
      'text': {'lineHeight': 1.8},
    });
    expect(ThemeDoc.fromJson(part.toJson()), part);
    expect(const ThemeDoc().isEmpty, isTrue);
  });

  test('over: each value set on top, the rest from below', () {
    const mine = ThemeDoc(
      light: {'background': 0xFFFFFFFF},
      fonts: ThemeFonts(note: 'Merriweather'),
      text: ThemeText(size: 1.2),
    );
    final both = mine.over(full);
    expect(both.light, {'background': 0xFFFFFFFF, 'highlight': 0x80EAB308, 'callout.warning': 0xFFEA580C});
    expect(both.dark, full.dark);
    expect(
      (both.fonts.app, both.fonts.note, both.fonts.code),
      ('Libre Baskerville', 'Merriweather', 'IBM Plex Mono'),
    );
    expect((both.text.size, both.text.lineHeight), (1.2, 1.8));
    expect((both.radius, both.border, both.name), (0.4, 1.5, 'Paper'));
  });

  test('a colour set and taken out in one mode; corners and borders taken out', () {
    final set = const ThemeDoc().withColor(ThemeBrightness.dark, 'link', 0xFF60A5FA);
    expect(set.light, isEmpty);
    expect(set.dark, {'link': 0xFF60A5FA});
    expect(set.withColor(ThemeBrightness.dark, 'link', null).isEmpty, isTrue);
    final bare = full.without(radius: true, shadow: true);
    expect((bare.radius, bare.shadow, bare.border), (null, null, 1.5));
  });

  test('read leniently: unknown keys, bad colours and values out of range are left out or held in', () {
    final doc = ThemeDoc.fromJson({
      'light': {'background': '#fff', 'sparkle': '#000', 'border': 'nope', 'canvas.7': '#000'},
      'radius': 99,
      'border': 'thick',
      'fonts': {'app': '', 'note': 'Lora'},
      'text': {'headingWeight': 655, 'headingColor': 'rainbow', 'size': 0.1},
    });
    expect(doc.light, {'background': 0xFFFFFFFF});
    expect((doc.radius, doc.border), (4.0, null));
    expect((doc.fonts.app, doc.fonts.note), (null, 'Lora'));
    expect((doc.text.headingWeight, doc.text.headingColor, doc.text.size), (700, null, 0.5));
    expect(ThemeDoc.fromJson('not a map').isEmpty, isTrue);
  });

  test('the colour keys: shadcn’s 27, the note’s, 13 callouts, 6 canvas colours, 5 charts, 5 for code', () {
    expect(ColorSlots.app, hasLength(27));
    expect(ColorSlots.callouts, hasLength(13));
    expect(ColorSlots.all, hasLength(27 + 2 + 13 + 6 + 5 + 10 + 5 + 16));
    for (final MapEntry(:key, :value) in ColorSlots.fallbacks.entries) {
      expect(ColorSlots.app, containsAll([key, value]));
    }
  });

  test('a missing colour takes its pair’s, as shadcn pairs them; one set stays', () {
    final filled = ColorSlots.withFallbacks({
      'background': 1,
      'foreground': 2,
      'card': 3,
      'border': 4,
      'primary': 5,
      'primaryForeground': 6,
      'secondary': 7,
      'secondaryForeground': 8,
      'sidebarAccent': 9,
    });
    expect(filled['cardForeground'], 2);
    expect((filled['popover'], filled['popoverForeground']), (3, 2), reason: 'card, then its text');
    expect((filled['accent'], filled['accentForeground']), (7, 8));
    expect((filled['input'], filled['ring']), (4, 5));
    expect((filled['sidebar'], filled['sidebarForeground'], filled['sidebarBorder']), (1, 2, 4));
    expect((filled['sidebarPrimary'], filled['sidebarRing']), (5, 5));
    expect(filled['sidebarAccent'], 9);
    expect(filled['sidebarAccentForeground'], 8, reason: 'accent’s text, from secondary’s');
  });

  test('dark mode’s fonts and shadow over light’s; a theme’s own covers a dark one below', () {
    const base = ThemeDoc(
      fonts: ThemeFonts(app: 'Inter', code: 'Geist Mono'),
      darkFonts: ThemeFonts(code: 'Fira Code'),
      shadow: ThemeShadow(opacity: 0.1),
      darkShadow: ThemeShadow(opacity: 0.4),
    );
    expect(base.fontsIn(ThemeBrightness.dark).code, 'Fira Code');
    expect(base.fontsIn(ThemeBrightness.dark).app, 'Inter');
    expect(base.fontsIn(ThemeBrightness.light).code, 'Geist Mono');
    expect(base.shadowIn(ThemeBrightness.dark)!.opacity, 0.4);
    final over = const ThemeDoc(
      fonts: ThemeFonts(code: 'JetBrains Mono'),
      shadow: ThemeShadow(opacity: 0.2),
    ).over(base);
    expect(over.fontsIn(ThemeBrightness.dark).code, 'JetBrains Mono', reason: 'set for both modes');
    expect(over.shadowIn(ThemeBrightness.dark)!.opacity, 0.2);
    final round = ThemeDoc.fromJson(
      const ThemeDoc(
        tracking: 0.025,
        spacing: 4.5,
        fonts: ThemeFonts(serif: 'Lora'),
        darkFonts: ThemeFonts(app: 'Outfit'),
        darkShadow: ThemeShadow.none,
      ).toJson(),
    );
    expect(
      (round.tracking, round.spacing, round.fonts.serif, round.darkFonts.app),
      (0.025, 4.5, 'Lora', 'Outfit'),
    );
    expect(round.darkShadow, ThemeShadow.none);
    expect(ThemeDoc.fromJson({'tracking': 3, 'spacing': 100}).spacing, ThemeDoc.maxSpacing);
  });

  test('the shadow’s sizes', () {
    const s = ThemeShadow(color: 0xFF102030, opacity: 0.2, blur: 3, spread: 0, x: 1, y: 2);
    final xs = s.layers(ShadowSize.xs).single;
    expect((xs.x, xs.y, xs.blur, xs.spread, xs.alpha), (1.0, 2.0, 3.0, 0.0, 0.1));
    expect(xs.color, 0xFF102030);
    final md = s.layers(ShadowSize.md);
    expect(md, hasLength(2));
    expect((md[1].x, md[1].y, md[1].blur, md[1].spread), (1.0, 2.0, 4.0, -1.0));
    expect(md[1].alpha, 0.2);
    expect(s.layers(ShadowSize.xl)[1].y, 8);
    expect(s.layers(ShadowSize.xl2).single.alpha, 0.5, reason: '2.5 times');
    expect(ThemeShadow.none.layers(ShadowSize.lg), isEmpty);
  });

  test('the app’s own shadow has Tailwind’s sizes, as shadcn/ui without a theme’s', () {
    const own = ThemeShadow();
    expect(own.isDefault, isTrue);
    expect(own.layers(ShadowSize.xs), tailwindShadow(ShadowSize.xs));
    final xl2 = own.layers(ShadowSize.xl2).single;
    expect((xl2.y, xl2.blur, xl2.spread, xl2.alpha), (25.0, 50.0, -12.0, 0.25));
    expect(own.layers(ShadowSize.md), hasLength(2));
    expect(const ThemeShadow(opacity: 0.1).isDefault, isFalse);
  });

  test('fonts and text: copyWith changes one value and keeps the others', () {
    const fonts = ThemeFonts(app: 'Inter', code: 'Fira Code');
    expect(fonts.copyWith(note: 'Lora').toJson(), {'app': 'Inter', 'code': 'Fira Code', 'note': 'Lora'});
    expect(fonts.copyWith(serif: 'Lora').names, {'Inter', 'Fira Code', 'Lora'});
    const text = ThemeText(size: 1.1, headingColor: HeadingColor.accent);
    expect(text.copyWith(lineHeight: 1.8).toJson(), {
      'headingColor': 'accent',
      'lineHeight': 1.8,
      'size': 1.1,
    });
  });
}
