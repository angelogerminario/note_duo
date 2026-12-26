import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:theme_files/theme_files.dart' show contrastOf, reach;

import 'tokens.dart';
import 'ui_colors.dart';

/// The grounds of the app: the frame (the side columns, the row of tabs, a phone's Home), the page's
/// bar, tinted in the accent, and, on one of those, what is the page's again (a floating bar, a
/// terminal).
enum ThemeSurface { frame, bar, page }

/// [child] on another ground than the page's: the theme's text, quiet text, lines, cards and fields
/// there are the ones worked out for it, so whatever stands on it can be read without knowing where it
/// is. Menus, sheets and dialogs opened from it are the page's.
class SurfaceTheme extends StatelessWidget {
  const SurfaceTheme(this.surface, {super.key, required this.child});

  final ThemeSurface surface;
  final Widget child;

  /// Whose theme a route opened from [context] over [navigator] takes: a caller's on the frame or the
  /// bar is only for that ground.
  static BuildContext over(BuildContext context, BuildContext navigator) {
    final base = _recipes[context.theme]?.base;
    return base != null && !identical(base, context.theme) && identical(base, navigator.theme)
        ? navigator
        : context;
  }

  @override
  Widget build(BuildContext context) {
    final data = _on(context.theme, context.tokens, surface);
    return FBasicTheme(
      data: data,
      child: IconTheme.merge(
        data: IconThemeData(color: data.colors.foreground),
        child: child,
      ),
    );
  }
}

/// Makes a theme like another with other colours.
typedef ThemeRecipe = FThemeData Function(FColors colors, UiColors ui);

/// How a theme was made, the page's own, and those made of it for the other grounds.
typedef _Recipe = ({ThemeRecipe make, FThemeData base, Map<ThemeSurface, FThemeData> made});

final _recipes = Expando<_Recipe>('surfaces');

/// Keeps how [theme] was made (`appTheme`), for the grounds that aren't the page's.
FThemeData keepRecipe(FThemeData theme, ThemeRecipe make) {
  _recipes[theme] = (make: make, base: theme, made: {ThemeSurface.page: theme});
  return theme;
}

/// Keeps for [copy] how [theme], which it was made from (another row height), was made.
FThemeData keepRecipeOf(FThemeData theme, FThemeData copy) {
  if (_recipes[theme] case final recipe?) _recipes[copy] = recipe;
  return copy;
}

/// [theme] as it is on [surface]; itself where it isn't the app's own (a test's).
FThemeData _on(FThemeData theme, DuoTokens tokens, ThemeSurface surface) {
  final recipe = _recipes[theme];
  if (recipe == null) return theme;
  return recipe.made[surface] ??= _made(recipe, tokens, surface);
}

FThemeData _made(_Recipe recipe, DuoTokens tokens, ThemeSurface surface) {
  final colors = recipe.base.colors, ui = tokens.ui;
  final made = switch (surface) {
    ThemeSurface.page => recipe.base,
    ThemeSurface.bar => recipe.make(
      colors.copyWith(foreground: tokens.color('barText'), mutedForeground: tokens.color('barMuted')),
      ui,
    ),
    ThemeSurface.frame => recipe.make(_frame(colors, tokens), ui.onFrame(tokens.palette)),
  };
  _recipes[made] = recipe;
  return made;
}

/// forui's colours on the frame.
FColors _frame(FColors colors, DuoTokens tokens) {
  final card = tokens.color('frameCard');
  final red = Color(
    reach(colors.destructive.toARGB32(), [tokens.ui.sidebar.toARGB32(), card.toARGB32()], 4.5),
  );
  final on = tokens.ui.sidebarColors(colors);
  // The lines between a card's rows are seen on it.
  final faint = contrastOf(on.border.toARGB32(), card.toARGB32()) < 1.15;
  final border = faint ? Color.alphaBlend(on.foreground.withValues(alpha: 0.12), card) : on.border;
  return on.copyWith(border: border, card: card, muted: tokens.frameHover, destructive: red, error: red);
}
