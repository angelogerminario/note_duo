import 'dart:math' as math;

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:theme_files/theme_files.dart';

import 'surface_theme.dart';
import 'theme_fonts.dart';
import 'theme_motion.dart';
import 'theme_options.dart';
import 'theme_resolve.dart';
import 'theme_styles.dart';
import 'tokens.dart' show DuoTokens;
import 'touch.dart';
import 'ui_colors.dart';

/// The app's forui theme (internal FORUI §4): [doc]'s colours in [brightness] (the theme on screen,
/// `resolveTheme`; [options]' without the vault's themes when not given) where shadcn/ui puts them
/// (`shadcnThemeData`), its corners as shadcn/ui steps them ([themeRadius]), border, focus ring,
/// shadows, letter spacing ([trackedTypeface]), spacing and app font in that mode, at touch or
/// desktop sizes times the Scale ([ScaleChoice]), with the sidebars' rows a size up
/// ([sidebarSizes]); no haptics when the user turned them off.
FThemeData appTheme(ThemeOptions options, Brightness brightness, TargetPlatform platform, {ThemeDoc? doc}) {
  final theme = doc ?? resolveTheme(options, const VaultThemes());
  final mode = brightness == Brightness.dark ? ThemeBrightness.dark : ThemeBrightness.light;
  final touch = usesTouchSizes(options, platform);
  final colors = themeColors(theme, brightness);
  final ui = UiColors(colors, theme.colors(mode));
  final typeface = FTypeface.inherit(
    colors: colors,
    touch: touch,
    fontFamily: fontFamily(theme.fontsIn(mode).app, DefaultFonts.sans),
  );
  final scale = options.scale.factor;
  final typography = FTypography(
    display: trackedTypeface(typeface, theme.tracking, headings: true),
    body: trackedTypeface(typeface, theme.tracking),
  ).scale(sizeScalar: scale);
  final radius = themeRadius(theme.radius ?? 1);
  final shadow = theme.shadowIn(mode);
  final space = spacingScale(theme);
  final base = FStyle.inherit(colors: colors, typography: typography, touch: touch);
  final style = base.copyWith(
    sizes: base.sizes.scale(scale),
    tappableStyle: pressStyle,
    borderRadius: radius,
    borderWidth: theme.border ?? 1,
    shadow: shadowLayers(shadow, ShadowSize.md),
    pagePadding: .value(base.pagePadding * space),
    focusedOutlineStyle: FFocusedOutlineStyle(color: ui.ring, borderRadius: radius.md),
  );
  FThemeData made(FColors on, UiColors uiOn) {
    final data = shadcnThemeData(
      debugLabel: 'Note Duo ${theme.name ?? options.theme} ${brightness.name}',
      colors: on,
      ui: uiOn,
      raised: (colors: colors, ui: ui),
      typography: typography,
      style: style,
      touch: touch,
      haptics: options.haptics ? const FHapticFeedback() : const FHapticFeedback.none(),
      shadow: shadow,
      scale: scale,
    );
    return withMotion(data, touch: touch).copyWith(
      sidebarStyle: sidebarSizes(
        data.typography,
        sizeScaling(options, platform),
        close: !touch && !isTouchPlatform(platform),
        space: space,
        hovered: DuoTokens(data, look: theme).frameHover,
        picked: ui.sidebarAccent,
        lit: ui.sidebarPrimary,
      ),
    );
  }

  return keepRecipe(made(colors, ui), made);
}

/// forui's corners from a theme's [roundness] (its `radius`, times 0.625rem) as shadcn/ui
/// steps them: each step a few points from the radius (forui's are 10 ± 2, 4, 6 … at 1;
/// shadcn/ui's `--radius-sm` is the radius less 4, `-md` less 2, `-xl` 4 more), none under 0;
/// square at 0 (Appearance › Corners' Square). Pills stay pills (shadcn/ui's `rounded-full`
/// isn't the radius).
FBorderRadius themeRadius(double roundness) {
  final r = 10 * roundness;
  BorderRadius at(double step) =>
      BorderRadius.all(Radius.circular(roundness <= 0 ? 0 : math.max(0, r + step)));
  return FBorderRadius(
    xs2: at(-6),
    xs: at(-4),
    sm: at(-2),
    md: at(0),
    lg: at(4),
    xl: at(8),
    xl2: at(12),
    xl3: at(16),
  );
}

/// [typeface] with a theme's letter spacing ([tracking], in em);
/// with [headings], its big sizes (24 and up) tighter, as shadcn/ui's `tracking-tight` (0.025
/// em less). Without one, forui's own.
FTypeface trackedTypeface(FTypeface typeface, double? tracking, {bool headings = false}) {
  if (tracking == null) return typeface;
  TextStyle at(TextStyle s) {
    final size = s.fontSize ?? 16;
    final em = headings && size >= 24 ? tracking + titleTracking : tracking;
    return s.copyWith(letterSpacing: em * size);
  }

  final t = typeface;
  return t.copyWith(
    xs3: at(t.xs3),
    xs2: at(t.xs2),
    xs: at(t.xs),
    sm: at(t.sm),
    md: at(t.md),
    lg: at(t.lg),
    xl: at(t.xl),
    xl2: at(t.xl2),
    xl3: at(t.xl3),
    xl4: at(t.xl4),
    xl5: at(t.xl5),
    xl6: at(t.xl6),
    xl7: at(t.xl7),
    xl8: at(t.xl8),
  );
}

/// How a theme's spacing unit (4 the app's own) scales the app's gaps
/// and padding: 1 at 4, 0.5 to 2 at its ends.
double spacingScale(ThemeDoc? theme) => (theme?.spacing ?? 4) / 4;

/// How far apart a sidebar's rows are on a computer: one right under another, so many files are in
/// sight.
const closeSidebarRow = 28.0;

/// forui's sidebars in the app's sizes (the shell's sidebar, the file tree, Settings' pages). Under a
/// finger a size up: a row's text at body `md` instead of `sm`, its icons 2 larger, 36 around the
/// text, a little more room around the icon. [close], on a computer: text at `sm`, rows
/// [closeSidebarRow] tall with nothing between them. A section's label is at
/// `sm` semibold instead of `xs` medium. A row at rest is see-through (a page's rows, a phone's
/// Home, are no boxes); hovered or pressed it is [hovered]; the selected one [picked], a step further
/// from the frame, with its icon [lit], hovered too.
FSidebarStyleDelta sidebarSizes(
  FTypography type,
  double scaling, {
  bool close = false,
  double space = 1,
  required Color hovered,
  required Color picked,
  required Color lit,
}) {
  final text = (close ? type.body.sm : type.body.md).fontSize!, icon = text + 2;
  final around = close ? (closeSidebarRow * scaling - icon) / 2 : (36 * scaling - text) / 2;
  return .delta(
    groupStyle: .delta(
      childrenSpacing: close ? 0 : null,
      labelStyle: .delta(fontSize: type.body.sm.fontSize, fontWeight: FontWeight.w600),
      itemStyle: .delta(
        // forui's row text has a line height of 1: the row is the icon and its padding.
        textStyle: .delta([
          .all(.delta(fontSize: text)),
          .exact({.selected}, const .delta(fontWeight: FontWeight.w500)),
        ]),
        iconStyle: .delta([
          .all(.delta(size: icon)),
          .exact({.selected}, .delta(color: lit)),
        ]),
        backgroundColor: .delta([
          .base(const Color(0x00000000)),
          .exact({.hovered, .pressed}, hovered),
          .exact({.disabled}, const Color(0x00000000)),
          .exact({.selected, .selected.and(.hovered), .selected.and(.pressed)}, picked),
        ]),
        collapsibleIconStyle: .delta([.all(.delta(size: text))]),
        padding: .value(
          EdgeInsets.symmetric(horizontal: 10 * scaling * space, vertical: math.max(0, around)),
        ),
        iconSpacing: (close ? 8 : 10) * scaling * space,
      ),
    ),
  );
}

/// The app's spacing and shell sizes scale for the Size option (`SizeScale`, beside the
/// theme): 1.25 with forui's touch sizes, 1 with the desktop's, times the Scale.
double sizeScaling(ThemeOptions options, TargetPlatform platform) =>
    (usesTouchSizes(options, platform) ? 1.25 : 1) * options.scale.factor;

/// The theme's brightness for the Appearance mode: System follows the device's.
Brightness appBrightness(AppearanceMode mode, Brightness platform) => switch (mode) {
  AppearanceMode.system => platform,
  AppearanceMode.light => Brightness.light,
  AppearanceMode.dark => Brightness.dark,
};

/// Whether the theme uses forui's touch sizes: on iOS and iPadOS unless the user picked the
/// desktop's, and the reverse on the Mac.
bool usesTouchSizes(ThemeOptions options, TargetPlatform platform) =>
    options.size.touchSizes(isTouchDevice: isTouchPlatform(platform));

/// [options]' colours without the vault's themes (the app's window colour, tests).
FColors appColors(ThemeOptions options, Brightness brightness) =>
    themeColors(resolveTheme(options, const VaultThemes()), brightness);

/// [doc]'s colours in [brightness] as forui's [FColors]; forui's error is the destructive, its
/// barrier the theme's `overlay` (forui's own without one).
FColors themeColors(ThemeDoc doc, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final fallback = defaultLook.colors(dark ? ThemeBrightness.dark : ThemeBrightness.light);
  final set = doc.colors(dark ? ThemeBrightness.dark : ThemeBrightness.light);
  Color c(String key) => Color(set[key] ?? fallback[key]!);
  return FColors(
    brightness: brightness,
    systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
    barrier: Color(set['overlay'] ?? (dark ? 0x7A000000 : 0x33000000)),
    background: c('background'),
    foreground: c('foreground'),
    primary: c('primary'),
    primaryForeground: c('primaryForeground'),
    secondary: c('secondary'),
    secondaryForeground: c('secondaryForeground'),
    muted: c('muted'),
    mutedForeground: c('mutedForeground'),
    destructive: c('destructive'),
    destructiveForeground: c('destructiveForeground'),
    error: c('destructive'),
    errorForeground: c('destructiveForeground'),
    card: c('card'),
    border: c('border'),
  );
}
