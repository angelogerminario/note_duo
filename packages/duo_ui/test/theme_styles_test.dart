// A theme's shadcn/ui colours, corners, shadows, letter spacing and spacing where shadcn/ui
// puts them (internal 1243): forui's menus, rows, fields, sidebar and focus ring, and the
// app's own tokens.
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FCheckboxVariant;
import 'package:theme_files/theme_files.dart';

const _theme = ThemeDoc(
  light: {
    'background': 0xFFFFFFFF,
    'foreground': 0xFF111111,
    'card': 0xFFF8F8F8,
    'popover': 0xFFFAF0E6,
    'popoverForeground': 0xFF222222,
    'accent': 0xFFE0F0FF,
    'accentForeground': 0xFF003366,
    'input': 0xFFCCCCCC,
    'ring': 0xFF3366FF,
    'sidebar': 0xFFF0F0F0,
    'sidebarAccent': 0xFFE8E8E8,
    'border': 0xFFDDDDDD,
    'secondary': 0xFFEEEEEE,
  },
  radius: 0.6,
  tracking: 0.02,
  spacing: 5,
  shadow: ThemeShadow(opacity: 0.2, blur: 4, y: 2),
);

FThemeData _forui(ThemeDoc doc) =>
    appTheme(const ThemeOptions(), Brightness.light, TargetPlatform.macOS, doc: doc.over(defaultLook));

Color? _fill(Decoration d) => switch (d) {
  final ShapeDecoration s => s.color,
  final BoxDecoration b => b.color,
  _ => null,
};

/// A field's border's colour (an `OutlineInputBorder`, Material's: not imported here).
// ignore: avoid_dynamic_calls
Color _side(Object border) => (border as dynamic).borderSide.color as Color;

void main() {
  test('shadcn/ui’s colours forui lacks: the theme’s, else each its pair’s', () {
    final forui = _forui(const ThemeDoc());
    final pairs = UiColors(forui.colors, const {'card': 0xFF123456, 'secondary': 0xFF654321});
    expect(pairs.popover, forui.colors.card, reason: 'forui’s card, not the map’s: only its own keys');
    expect(pairs.accent, forui.colors.secondary);
    expect(pairs.input, forui.colors.border);
    final own = UiColors(forui.colors, _theme.light);
    expect(own.popover, const Color(0xFFFAF0E6));
    expect(own.sidebarAccentForeground, own.accentForeground, reason: 'the accent’s text, as its pair');
  });

  test('menus on the popover, rows lit in the accent, fields in the input and the ring', () {
    final forui = _forui(_theme);
    final menuItem = forui.popoverMenuStyle.itemGroupStyle.itemStyles.resolve({});
    expect(_fill(menuItem.contentDecoration.resolve({})), const Color(0xFFFAF0E6), reason: 'the popover');
    final row = forui.itemStyles.resolve({});
    expect(_fill(row.contentDecoration.resolve({FTappableVariant.hovered})), const Color(0xFFE0F0FF));
    final field = forui.textFieldStyles.md.border;
    expect(_side(field.resolve({})), const Color(0xFFCCCCCC));
    expect(
      _side(field.resolve({FTextFieldVariant.focused})),
      const Color(0xFF3366FF),
      reason: 'focused: the ring',
    );
    expect(forui.style.focusedOutlineStyle.color, const Color(0xFF3366FF));
    expect(_fill(forui.sidebarStyle.decoration), const Color(0xFFF0F0F0), reason: 'the sidebar’s own');
    expect(_fill(forui.dialogStyle.decoration), const Color(0xFFFAF0E6), reason: 'dialogs raised, as menus');
  });

  test('a sidebar row: see-through at rest, the frame’s steps under the mouse and selected', () {
    for (final brightness in Brightness.values) {
      final doc = defaultLook;
      final forui = appTheme(const ThemeOptions(), brightness, TargetPlatform.macOS, doc: doc);
      final row = forui.sidebarStyle.groupStyle.itemStyle, tokens = DuoTokens(forui, look: doc);
      const selected = FTappableVariant.selected, hovered = FTappableVariant.hovered;
      expect(row.backgroundColor.resolve({}).a, 0);
      expect(row.backgroundColor.resolve({FTappableVariant.disabled}).a, 0);
      final tint = tokens.ui.sidebarAccent;
      expect(row.backgroundColor.resolve({selected}), tint);
      expect(row.backgroundColor.resolve({selected, hovered}), tint, reason: 'the page you are on, still');
      expect(row.backgroundColor.resolve({selected, FTappableVariant.pressed}), tint);
      expect(row.backgroundColor.resolve({hovered}), tokens.frameHover);
      expect(row.iconStyle.resolve({selected}).color, tokens.ui.sidebarPrimary);
      expect(row.iconStyle.resolve({hovered}).color, tokens.ui.sidebarForeground);
    }
  });

  testWidgets('a menu’s item that is off has no box of its own', (tester) async {
    late Decoration? off, over;
    late Color? behind;
    await tester.pumpWidget(
      FBasicTheme(
        data: _forui(const ThemeDoc()),
        child: Builder(
          builder: (context) {
            final item = menuGroupStyle(context).itemStyles.resolve({FTappableVariant.disabled});
            off = item.contentDecoration.resolve({FTappableVariant.disabled});
            over = item.contentDecoration.resolve({FTappableVariant.hovered});
            behind = item.backgroundColor.resolve({FTappableVariant.disabled});
            return const SizedBox();
          },
        ),
      ),
    );
    expect(_fill(off!)!.a, 0);
    expect(behind!.a, 0);
    expect(_fill(over!)!.a, 1, reason: 'forui’s fill under the mouse');
  });

  testWidgets('a sidebar row is as tall as the lists count on, at each size and text scale', (tester) async {
    for (final (platform, scaler) in [
      (TargetPlatform.iOS, TextScaler.noScaling),
      (TargetPlatform.macOS, TextScaler.noScaling),
      (TargetPlatform.iOS, const TextScaler.linear(1.6)),
    ]) {
      late double extent;
      final row = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData(textScaler: scaler),
            child: FBasicTheme(
              data: appTheme(const ThemeOptions(), Brightness.light, platform),
              child: ListView(
                children: [
                  Builder(
                    builder: (context) {
                      extent = SidebarRowSlot.extentOf(context);
                      return SidebarRowSlot(
                        key: row,
                        lines: const [SidebarLine()],
                        child: FSidebarItem(
                          icon: const Icon(FLucideIcons.folder),
                          label: const Text('Daily'),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byKey(row)).height, closeTo(extent, 1), reason: '$platform $scaler');
    }
  });

  test('an empty checkbox has a clear line, a checked one its fill', () {
    BorderSide side(FThemeData forui, Set<FCheckboxVariant> states) =>
        ((forui.checkboxStyle.decoration.resolve(states) as ShapeDecoration).shape as OutlinedBorder).side;
    for (final forui in [_forui(_theme), _forui(const ThemeDoc())]) {
      final empty = side(forui, {});
      expect(empty.color, forui.colors.mutedForeground, reason: 'not the paler input');
      expect(empty.width, greaterThanOrEqualTo(1));
      expect(side(forui, {FCheckboxVariant.disabled}).width, empty.width);
      expect(side(forui, {FCheckboxVariant.selected}), BorderSide.none);
      expect(
        _fill(forui.checkboxStyle.decoration.resolve({FCheckboxVariant.selected})),
        forui.colors.primary,
      );
    }
  });

  test('corners stepped as shadcn/ui’s, square at none; pills stay pills', () {
    final r = themeRadius(0.6); // 6 pt
    expect(r.md.topLeft.x, 6);
    expect(r.sm.topLeft.x, 4);
    expect(r.xs2.topLeft.x, 0, reason: 'none under 0');
    expect(r.lg.topLeft.x, 10);
    expect(themeRadius(1).md.topLeft.x, 10, reason: 'forui’s own at 1');
    expect(themeRadius(1).lg.topLeft.x, 14);
    expect(themeRadius(0).lg.topLeft.x, 0);
    expect(themeRadius(0).pill.topLeft.x, 100);
  });

  test('letter spacing in em of each size, headings tighter; spacing scales the gaps', () {
    final forui = _forui(_theme);
    final body = forui.typography.body.md;
    expect(body.letterSpacing, closeTo(0.02 * body.fontSize!, 1e-9));
    final title = forui.typography.display.xl3;
    expect(title.letterSpacing, closeTo((0.02 - 0.025) * title.fontSize!, 1e-9), reason: 'tracking-tight');
    expect(_forui(const ThemeDoc()).typography.body.md.letterSpacing, isNull, reason: 'none without one');
    final tokens = DuoTokens(forui, look: _theme);
    expect(tokens.gap, 10, reason: '8 × 5 / 4');
    expect(tokens.padding, 20);
  });

  test('shadows: the theme’s sizes; Tailwind’s for the app’s own', () {
    final tokens = DuoTokens(_forui(_theme), look: _theme);
    expect(tokens.shadow(ShadowSize.md), hasLength(2));
    expect(tokens.shadow(ShadowSize.xl2).single.color.a, closeTo(0.5, 1e-3), reason: '2.5 times 0.2');
    final plain = DuoTokens(_forui(const ThemeDoc()), look: defaultLook);
    expect(plain.windowShadow.single.blurRadius, 50, reason: 'Tailwind’s shadow-2xl');
    expect(shadowLayers(ThemeShadow.none, ShadowSize.lg), isEmpty);
  });

  test('the default theme has every shadcn/ui colour; the accent reaches the ring and the sidebar', () {
    final own = defaultLook;
    for (final key in ColorSlots.app) {
      expect(own.light[key], isNotNull, reason: 'light $key');
      expect(own.dark[key], isNotNull, reason: 'dark $key');
    }
    final accented = resolveTheme(const ThemeOptions(accent: AccentColor.red), const VaultThemes());
    final red = accented.light['primary'];
    expect(accented.light['ring'], red);
    expect(accented.light['sidebarPrimary'], red);
    expect(accented.dark['sidebarRing'], accented.dark['primary']);
  });
}
