import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:theme_files/theme_files.dart';

void main() {
  group('ThemeOptions (internal FORUI §4)', () {
    test('the defaults are the stock look: System, Duo with its own accent, the platform’s size', () {
      const o = ThemeOptions();
      expect((o.mode, o.accent, o.size), (AppearanceMode.system, AccentColor.base, SizeChoice.platform));
      final duo = builtinThemes.first.doc;
      expect(appColors(o, Brightness.light).background, Color(duo.light['background']!));
      expect(appColors(o, Brightness.dark).primary, Color(duo.dark['primary']!));
    });

    test('the option lists', () {
      expect(AppearanceMode.values.map((m) => m.label), ['System', 'Light', 'Dark']);
      expect(AccentColor.values.map((a) => a.label), [
        'Theme’s Own',
        'Red',
        'Rose',
        'Orange',
        'Yellow',
        'Green',
        'Blue',
        'Violet',
        'Custom',
      ]);
      expect(AccentColor.base.primary(Brightness.light), isNull);
      expect(SizeChoice.values.map((s) => s.label), ['Default', 'Touch', 'Desktop']);
    });

    test('the accent reaches forui’s colours, its text one that can be read', () {
      for (final accent in [AccentColor.rose, AccentColor.yellow]) {
        for (final brightness in Brightness.values) {
          final colors = appColors(ThemeOptions(accent: accent), brightness);
          expect(colors.primary, accent.primary(brightness));
          expect(
            contrastOf(colors.primaryForeground.toARGB32(), colors.primary.toARGB32()),
            greaterThanOrEqualTo(4.5),
          );
        }
      }
    });

    test('the size: touch on iOS, desktop on the Mac, unless picked', () {
      const o = ThemeOptions();
      expect(usesTouchSizes(o, TargetPlatform.iOS), isTrue);
      expect(usesTouchSizes(o, TargetPlatform.macOS), isFalse);
      expect(usesTouchSizes(o.copyWith(size: SizeChoice.desktop), TargetPlatform.iOS), isFalse);
      expect(usesTouchSizes(o.copyWith(size: SizeChoice.touch), TargetPlatform.macOS), isTrue);
      expect(sizeScaling(o, TargetPlatform.iOS), 1.25);
      expect(sizeScaling(o, TargetPlatform.macOS), 1);
      expect(sizeScaling(o.copyWith(size: SizeChoice.desktop), TargetPlatform.iOS), 1);
      expect(appTheme(o, Brightness.light, TargetPlatform.iOS).colors.brightness, Brightness.light);
    });

    test('the Scale: forui’s type, fields and buttons and the app’s spacing times its step', () {
      const o = ThemeOptions(size: SizeChoice.desktop);
      expect(ScaleChoice.values.map((s) => s.label), ['80%', '90%', '100%', '110%', '125%']);
      final normal = appTheme(o, Brightness.light, TargetPlatform.macOS);
      final small = appTheme(o.copyWith(scale: ScaleChoice.x80), Brightness.light, TargetPlatform.macOS);
      expect(small.typography.body.sm.fontSize, closeTo(normal.typography.body.sm.fontSize! * 0.8, 0.01));
      expect(small.style.sizes.field.md, closeTo(normal.style.sizes.field.md * 0.8, 0.01));
      final (b, s) = (normal.buttonStyles.ghost.sm, small.buttonStyles.ghost.sm);
      expect(s.contentStyle.constraints.minHeight, closeTo(b.contentStyle.constraints.minHeight * 0.8, 0.01));
      expect(
        s.iconContentStyle.constraints.minWidth,
        closeTo(b.iconContentStyle.constraints.minWidth * 0.8, 0.01),
      );
      expect(sizeScaling(o.copyWith(scale: ScaleChoice.x80), TargetPlatform.macOS), closeTo(0.8, 1e-9));
      expect(
        sizeScaling(const ThemeOptions(scale: ScaleChoice.x110), TargetPlatform.iOS),
        closeTo(1.375, 1e-9),
      );
    });

    test('the Scale is kept with the size, only when not 100%; an unknown one is 100%', () {
      const o = ThemeOptions(scale: ScaleChoice.x90);
      expect(o.toJson()['scale'], 'x90');
      expect(o.toVaultJson().containsKey('scale'), isFalse, reason: 'the device’s, not the vault’s');
      expect(const ThemeOptions().toJson().containsKey('scale'), isFalse);
      expect(ThemeOptions.fromJson(o.toJson()), o);
      expect(ThemeOptions.fromJson({...o.toJson(), 'scale': 'x300'}).scale, ScaleChoice.x100);
      expect(o.themed('builtin:x').scale, ScaleChoice.x90, reason: 'another theme keeps it');
      expect(o.withVaultLook(const {}).scale, ScaleChoice.x90);
    });

    test('a theme’s note, callout and canvas colours reach the tokens; the default has its own', () {
      const light = ThemeBrightness.light;
      final forui = appTheme(const ThemeOptions(), Brightness.light, TargetPlatform.iOS);
      final named = NamedColors(Brightness.light);
      final plain = DuoTokens(forui, look: resolveTheme(const ThemeOptions(), const VaultThemes()));
      expect(plain.link, forui.colors.primary);
      expect(plain.highlight.toARGB32(), defaultLook.light['highlight']);
      expect(calloutStyle('tip', plain.named).color.toARGB32(), named.teal.toARGB32());
      expect(plain.editor.body.fontFamily, forui.typography.body.md.fontFamily);
      expect(plain.editor.heading(1).fontWeight, FontWeight.w700);
      final doc = const ThemeDoc()
          .withColor(light, 'link', 0xFF0000FF)
          .withColor(light, 'callout.tip', 0xFF00FF00)
          .withColor(light, 'canvas.1', 0xFF123456)
          .copyWith(
            fonts: const ThemeFonts(note: 'Lora', code: 'Fira Code'),
          );
      final themed = DuoTokens(forui, look: doc.over(defaultLook));
      expect(themed.link, const Color(0xFF0000FF));
      expect(calloutStyle('tip', themed.named).color, const Color(0xFF00FF00));
      expect(canvasColor('1', themed.named), const Color(0xFF123456));
      expect(themed.editor.heading(2).fontFamily, 'Lora');
      expect(themed.editor.mono.fontFamily, 'Fira Code');
    });

    test('saved by name and read back; unknown names are the defaults', () {
      const o = ThemeOptions(
        mode: AppearanceMode.dark,
        contrast: ThemeContrast.high,
        accent: AccentColor.blue,
      );
      expect(ThemeOptions.fromJson(o.toJson()), o);
      expect(ThemeOptions.fromJson({'version': '2', 'base': 'zinc', 'contrast': 'x'}), const ThemeOptions());
      final themed = ThemeOptions(
        theme: 'builtin:cyberpunk',
        accent: AccentColor.custom,
        accentColor: 0xFF12AB34,
        custom: const ThemeDoc(
          radius: 0.5,
          fonts: ThemeFonts(note: 'Lora'),
        ).withColor(ThemeBrightness.dark, 'callout.tip', 0xFF00FF00),
        haptics: false,
      );
      expect(ThemeOptions.fromJson(themed.toJson()), themed);
      expect(const ThemeOptions().withVaultLook(themed.toVaultJson()), themed.copyWith(haptics: true));
      expect(themed.toVaultJson()['accentColor'], '#12AB34');
      expect(
        const ThemeOptions().toVaultJson(),
        containsPair('theme', isNull),
        reason: 'a default written as null: the vault file takes the key out',
      );
    });

    test('a save from before forui keeps its mode and accent, not its base', () {
      final old = {'mode': 'dark', 'base': 'slate', 'accent': 'rose', 'radius': 'pill', 'scaling': 'large'};
      expect(
        ThemeOptions.fromJson(old),
        const ThemeOptions(mode: AppearanceMode.dark, accent: AccentColor.rose),
      );
      expect(ThemeOptions.fromJson({'accent': 'teal'}).accent, AccentColor.base, reason: 'not in the list');
    });
  });

  test('the options change one at a time', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(appearanceProvider), const ThemeOptions());
    container.read(appearanceProvider.notifier)
      ..change((o) => o.copyWith(accent: AccentColor.violet))
      ..change((o) => o.copyWith(mode: AppearanceMode.dark));
    expect(
      container.read(appearanceProvider),
      const ThemeOptions(mode: AppearanceMode.dark, accent: AccentColor.violet),
    );
  });

  group('DuoTokens', () {
    DuoTokens tokens(Brightness brightness, {double scaling = 1}) =>
        DuoTokens(appTheme(const ThemeOptions(), brightness, TargetPlatform.android), scaling: scaling);

    test('named colors: one family of hues, another shade for a dark page', () {
      expect(tokens(Brightness.light).named.red, isNot(tokens(Brightness.dark).named.red));
      expect(tokens(Brightness.light).highlight, isNot(tokens(Brightness.dark).highlight));
    });

    // The sizes themselves are a look (internal 1024): what holds is that they follow the scale.
    test('spacing and shell sizes follow the scale', () {
      final desktop = tokens(Brightness.light), touch = tokens(Brightness.light, scaling: 1.25);
      expect(touch.gap, desktop.gap * 1.25);
      expect(touch.padding, desktop.padding * 1.25);
      expect(touch.metrics.columnWidth, desktop.metrics.columnWidth * 1.25);
    });

    test('the sidebars: close rows on a computer, a finger’s a size up (internal DESIGN §8)', () {
      double rowOf(TargetPlatform platform, SizeChoice size) {
        final theme = appTheme(ThemeOptions(size: size), Brightness.light, platform);
        final group = theme.sidebarStyle.groupStyle, item = group.itemStyle;
        final text = item.textStyle.resolve(const <FVariant>{}).fontSize!;
        final icon = item.iconStyle.resolve(const <FVariant>{}).size!;
        expect(icon, text + 2);
        expect(group.labelStyle.fontSize, theme.typography.body.sm.fontSize);
        expect(group.labelStyle.fontWeight, FontWeight.w600);
        return icon + item.padding.resolve(TextDirection.ltr).vertical + group.childrenSpacing;
      }

      expect(rowOf(TargetPlatform.macOS, SizeChoice.platform), closeSidebarRow);
      expect(rowOf(TargetPlatform.iOS, SizeChoice.platform), greaterThan(44));
      for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
        for (final size in SizeChoice.values) {
          expect(rowOf(platform, size), greaterThan(closeSidebarRow), reason: 'a finger');
        }
      }
    });

    test('editor styles come from forui typography', () {
      final t = tokens(Brightness.light);
      final typography = t.forui.typography;
      final editor = t.editor;
      expect(editor.body.fontSize, typography.body.md.fontSize);
      expect(editor.body.fontFamily, typography.body.md.fontFamily);
      expect(editor.body.color, t.forui.colors.foreground);
      final sizes = [for (var level = 1; level <= 6; level++) editor.heading(level).fontSize!];
      expect(sizes, orderedEquals(sizes.toList()..sort((a, b) => b.compareTo(a))), reason: 'steps down');
      expect(sizes.last, editor.body.fontSize, reason: 'never under the text');
      expect(editor.titleSize, greaterThan(sizes.first), reason: 'the note’s name over its headings');
      expect(editor.heading(1).fontWeight, FontWeight.w700);
      expect(editor.heading(6).fontWeight, FontWeight.w500);
      expect(editor.heading(9), editor.heading(6));
      expect(editor.mono.fontFamily, fontFamily(null, DefaultFonts.mono));
    });
  });

  test('the note’s name follows the text’s size and stays larger than an H1', () {
    final theme = appTheme(const ThemeOptions(), Brightness.light, TargetPlatform.android);
    EditorTextStyles styled(ThemeText text) => EditorTextStyles(theme, look: ThemeDoc(text: text));
    final plain = styled(const ThemeText());
    final big = styled(const ThemeText(size: 1.5));
    expect(big.titleSize, closeTo(plain.titleSize * 1.5, 1e-9));
    expect(big.heading(1).fontSize, closeTo(plain.heading(1).fontSize! * 1.5, 1e-9));
    final loud = styled(const ThemeText(headingSize: 2));
    expect(loud.titleSize, greaterThan(loud.heading(1).fontSize!));
  });

  group('callouts and canvas colors', () {
    const named = NamedColors(Brightness.light);

    test('callout types map to Obsidian icons and colors', () {
      expect(calloutStyle('WARNING', named).color, named.orange);
      expect(calloutStyle('WARNING', named).icon, FLucideIcons.triangleAlert);
      expect(calloutStyle('tldr', named).color, named.cyan);
      expect(calloutStyle('bug', named).color, named.red);
      expect(calloutStyle('cite', named).color, named.gray);
      expect(calloutStyle('unknown-type', named), calloutStyle('note', named));
    });

    test('canvas presets 1–6 and #RRGGBB', () {
      expect(canvasColor('1', named), named.red);
      expect(canvasColor('6', named), named.purple);
      expect(canvasColor('#336699', named), const Color(0xFF336699));
      expect(canvasColor(null, named), isNull);
      expect(canvasColor('', named), isNull);
      expect(canvasColor('#12345', named), isNull);
      expect(canvasColor('#GGGGGG', named), isNull);
      expect(canvasColor('7', named), isNull);
    });
  });
}
