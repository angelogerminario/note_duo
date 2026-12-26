import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'package:theme_files/theme_files.dart' show ThemeBrightness, ThemeDoc;

import 'theme_fonts.dart';
import 'tokens.dart' show ThemeLook;

/// Named text styles from forui's typography (internal DESIGN §3), for text outside forui's own
/// widgets: body sizes, the muted tone, headings and titles, code. Sizes
/// follow forui's steps (touch: xs 14, sm 16, md 18; desktop: 12, 14, 16), so the Size option
/// reaches them. Weights and tones combine: `context.text.sm.semiBold`, `context.text.mutedXs`.
@immutable
class AppTextStyles {
  AppTextStyles(FThemeData theme, {ThemeDoc? look})
    : _type = theme.typography,
      _colors = theme.colors,
      _look = look;

  final FTypography _type;
  final FColors _colors;
  final ThemeDoc? _look;

  TextStyle get xs2 => _type.body.xs2.copyWith(color: _colors.foreground);
  TextStyle get xs => _type.body.xs.copyWith(color: _colors.foreground);
  TextStyle get sm => _type.body.sm.copyWith(color: _colors.foreground);
  TextStyle get md => _type.body.md.copyWith(color: _colors.foreground);
  TextStyle get lg => _type.body.lg.copyWith(color: _colors.foreground);

  /// Secondary text: a row's detail, a footnote.
  TextStyle get mutedXs => xs.copyWith(color: _colors.mutedForeground);

  /// The words under a settings row and under a group of them.
  TextStyle get mutedNote => xs2.copyWith(color: _colors.mutedForeground);
  TextStyle get mutedSm => sm.copyWith(color: _colors.mutedForeground);

  /// A section's heading on a page: display `lg`, semibold.
  TextStyle get heading => _type.display.lg.copyWith(fontWeight: FontWeight.w600, color: _colors.foreground);

  /// A page's or a sheet's title: display `xl2`, semibold.
  TextStyle get title => _type.display.xl2.copyWith(fontWeight: FontWeight.w600, color: _colors.foreground);

  /// Code and logs at `xs`: the theme's code font (Geist Mono by default).
  TextStyle get mono {
    final mode = _colors.brightness == Brightness.dark ? ThemeBrightness.dark : ThemeBrightness.light;
    return xs.merge(
      TextStyle(
        fontFamily: fontFamily(_look?.fontsIn(mode).code, DefaultFonts.mono),
        fontFeatures: DefaultFonts.monoFeatures,
        height: 1.5,
      ),
    );
  }
}

extension AppTextStylesContext on BuildContext {
  /// The app's named text styles in the nearest forui theme.
  AppTextStyles get text => AppTextStyles(FTheme.of(this), look: ThemeLook.maybeOf(this));
}

extension TextStyleWeights on TextStyle {
  TextStyle get medium => copyWith(fontWeight: FontWeight.w500);
  TextStyle get semiBold => copyWith(fontWeight: FontWeight.w600);
  TextStyle get bold => copyWith(fontWeight: FontWeight.w700);
}
