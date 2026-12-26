import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:theme_files/theme_files.dart';

import 'app_theme.dart';
import 'ui_colors.dart';

// forui's widgets with a theme's colours where shadcn/ui puts them (FILE_FORMATS.md "The theme
// document"). forui's colours are shadcn/ui's first twelve; it draws menus on its card, lights rows
// in its secondary, borders fields in its border and makes no difference between the page and the
// sidebar. Each family of widgets here gets forui's colours with shadcn/ui's in their place: menus,
// the command palette, pickers and toasts the popover's; rows (and outline and ghost buttons) lit
// in the accent; fields bordered in the input, focused in the ring; the sidebar in the sidebar's;
// cards' text the card's; dialogs raised as menus are, radios bordered in the input, sliders on the
// muted, as shadcn/ui's. A checkbox's box is the exception: a clear line in the muted text's colour
// (the input's, on white, left the things still to do the hardest to see).

/// forui's theme with shadcn/ui's placements: [colors] forui's, [ui] shadcn/ui's others,
/// [typography] and [style] the app's (its corners, border, focus ring and menus' shadow), the
/// cards' and dialogs' shadows the theme's sizes of [shadow]; buttons' room times [scale] (the
/// Scale: [typography] and [style]'s sizes come scaled already). [raised]: the colours of what floats
/// over it, when they aren't made from [colors] (menus opened from the frame are the page's).
FThemeData shadcnThemeData({
  required FColors colors,
  required UiColors ui,
  ({FColors colors, UiColors ui})? raised,
  required FTypography typography,
  required FStyle style,
  required bool touch,
  required FHapticFeedback haptics,
  ThemeShadow? shadow,
  String? debugLabel,
  double scale = 1,
}) {
  const icons = FIcons.lucide();
  final over = raised ?? (colors: colors, ui: ui);
  final pop = over.ui.popoverColors(over.colors);
  final rows = ui.rowColors(colors);
  final fields = ui.fieldColors(colors);
  final picker = pop.copyWith(border: over.ui.input, primary: over.ui.ring);
  final bordered = colors.copyWith(mutedForeground: ui.input);
  final card = FCardStyle.inherit(
    colors: colors.copyWith(foreground: ui.cardForeground),
    typography: typography,
    style: style,
    touch: touch,
  );
  final dialog = FDialogStyle.inherit(
    colors: pop,
    typography: typography,
    style: style,
    hapticFeedback: haptics,
    touch: touch,
  );
  return FThemeData(
    debugLabel: debugLabel,
    touch: touch,
    colors: colors,
    typography: typography,
    icons: icons,
    style: style,
    hapticFeedback: haptics,
    buttonStyles: _buttons(colors, rows, typography, style, touch, scale),
    itemStyles: FItemStyles.inherit(colors: rows, typography: typography, style: style, touch: touch),
    itemGroupStyle: .inherit(
      colors: rows,
      typography: typography,
      style: style,
      hapticFeedback: haptics,
      touch: touch,
    ),
    tileStyles: FTileStyles.inherit(colors: rows, typography: typography, style: style),
    tileGroupStyle: .inherit(colors: rows, typography: typography, style: style, hapticFeedback: haptics),
    selectMenuTileStyle: .inherit(
      colors: pop,
      typography: typography,
      style: style,
      hapticFeedback: haptics,
      touch: touch,
    ),
    popoverStyle: .inherit(colors: pop, style: style),
    popoverMenuStyle: .inherit(
      colors: pop,
      style: style,
      typography: typography,
      hapticFeedback: haptics,
      touch: touch,
    ),
    selectStyle: .inherit(colors: picker, icons: icons, typography: typography, style: style, touch: touch),
    multiSelectStyle: .inherit(
      colors: picker,
      icons: icons,
      typography: typography,
      style: style,
      touch: touch,
    ),
    autocompleteStyle: .inherit(colors: picker, typography: typography, style: style, touch: touch),
    toasterStyle: .inherit(colors: pop, typography: typography, style: style, touch: touch),
    textFieldStyles: FTextFieldSizeStyles.inherit(
      colors: fields,
      // Said even when it is none: Material's text field puts its own 0.5 where nothing is.
      typography: typography.body.md.letterSpacing != null
          ? typography
          : typography.copyWith(body: trackedTypeface(typography.body, 0)),
      style: style,
      touch: touch,
    ),
    dateFieldStyle: .inherit(
      colors: fields,
      typography: typography,
      icons: icons,
      style: style,
      hapticFeedback: haptics,
      touch: touch,
    ),
    timeFieldStyle: .inherit(
      colors: fields,
      typography: typography,
      style: style,
      hapticFeedback: haptics,
      touch: touch,
    ),
    sidebarStyle: .inherit(
      colors: ui.sidebarColors(colors),
      typography: typography,
      icons: icons,
      style: style,
      touch: touch,
    ),
    cardStyle: FCardStyle(
      decoration: _shadowed(card.decoration, shadowLayers(shadow, ShadowSize.sm)),
      titleTextStyle: card.titleTextStyle,
      subtitleTextStyle: card.subtitleTextStyle,
      padding: card.padding,
    ),
    dialogStyle: dialog.copyWith(
      decoration: .value(_shadowed(dialog.decoration, shadowLayers(shadow, ShadowSize.lg))),
    ),
    checkboxStyle: _outlined(.inherit(colors: colors, icons: icons, style: style, touch: touch)),
    tabsStyle: _tabs(colors, typography, style),
    radioStyle: .inherit(colors: bordered, style: style, touch: touch),
    sliderStyles: FSliderStyles.inherit(
      colors: colors.copyWith(secondary: colors.muted),
      typography: typography,
      style: style,
      hapticFeedback: haptics,
    ),
  );
}

/// forui's segments; in the dark the picked one is lighter than the rest, as it is in the light.
FTabsStyle _tabs(FColors colors, FTypography typography, FStyle style) {
  final own = FTabsStyle.inherit(colors: colors, typography: typography, style: style);
  if (colors.brightness == Brightness.light) return own;
  final lit = Color.alphaBlend(colors.foreground.withValues(alpha: 0.18), colors.muted);
  return own.copyWith(indicatorDecoration: .value(recolored(own.indicatorDecoration, lit)));
}

/// The line round an empty checkbox, in points (forui's is 0.6).
const checkboxLine = 1.5;

/// [style] with its boxes' lines [checkboxLine] wide, in every state that has one.
FCheckboxStyle _outlined(FCheckboxStyle style) {
  Decoration line(Decoration box) => switch (box) {
    ShapeDecoration(:final RoundedSuperellipseBorder shape) when shape.side.style != BorderStyle.none =>
      ShapeDecoration(
        shape: shape.copyWith(side: shape.side.copyWith(width: checkboxLine)),
        color: box.color,
      ),
    _ => box,
  };
  return style.copyWith(
    decoration: FVariants.raw(line(style.decoration.base), {
      for (final MapEntry(:key, :value) in style.decoration.variants.entries) key: line(value),
    }),
  );
}

/// [shadow]'s [size] as Flutter draws it; none for
/// [ThemeShadow.none]. Without a shadow, forui's own.
List<BoxShadow> shadowLayers(ThemeShadow? shadow, ShadowSize size) => [
  for (final l in (shadow ?? const ThemeShadow()).layers(size))
    BoxShadow(
      color: Color(l.color).withValues(alpha: l.alpha),
      offset: Offset(l.x, l.y),
      blurRadius: l.blur,
      spreadRadius: l.spread,
    ),
];

/// forui's buttons, outline and ghost ones hovered and picked in the accent (shadcn/ui's
/// `hover:bg-accent`), an outline one on the page's background; the others forui's.
FButtonStyles _buttons(
  FColors colors,
  FColors rows,
  FTypography typography,
  FStyle style,
  bool touch,
  double scale,
) {
  final own = FButtonStyles.inherit(colors: colors, typography: typography, style: style, touch: touch);
  final lit = FButtonStyles.inherit(
    // Their icons and words at rest are the page's text, whatever the theme writes on its accent.
    colors: rows.copyWith(card: colors.background, secondaryForeground: colors.foreground),
    typography: typography,
    style: style,
    touch: touch,
  );
  FButtonSizeStyles sized(FButtonSizeStyles sizes) => scale == 1
      ? sizes
      : FButtonSizeStyles(
          .raw(scaledButton(sizes.base, scale), {
            for (final MapEntry(:key, :value) in sizes.variants.entries) key: scaledButton(value, scale),
          }),
        );
  return FButtonStyles(
    FVariants(
      sized(own.primary),
      variants: {
        [.primary]: sized(own.primary),
        [.secondary]: sized(own.secondary),
        [.destructive]: sized(own.destructive),
        [.outline]: sized(lit.outline),
        [.ghost]: sized(lit.ghost),
      },
    ),
  );
}

/// A forui button's room ([style]'s padding, gaps and least size) times [scale]; its text and
/// icons follow the theme's type, scaled already.
@visibleForTesting
FButtonStyle scaledButton(FButtonStyle style, double scale) => style.copyWith(
  contentStyle: style.contentStyle.copyWith(
    padding: .scale(scale),
    spacing: style.contentStyle.spacing * scale,
    constraints: style.contentStyle.constraints * scale,
  ),
  iconContentStyle: style.iconContentStyle.copyWith(
    padding: .scale(scale),
    constraints: style.iconContentStyle.constraints * scale,
  ),
);

/// [decoration] in [color] (a dialog's in the popover's: the command palette, shadcn/ui's
/// `CommandDialog`).
Decoration recolored(Decoration decoration, Color color) => switch (decoration) {
  final ShapeDecoration d => ShapeDecoration(
    shape: d.shape,
    color: color,
    gradient: d.gradient,
    image: d.image,
    shadows: d.shadows,
  ),
  final BoxDecoration d => d.copyWith(color: color),
  _ => decoration,
};

/// [decoration] with [shadows] under it (forui's cards and dialogs have none).
Decoration _shadowed(Decoration decoration, List<BoxShadow> shadows) => switch (decoration) {
  final ShapeDecoration d => ShapeDecoration(
    shape: d.shape,
    color: d.color,
    gradient: d.gradient,
    image: d.image,
    shadows: shadows,
  ),
  final BoxDecoration d => d.copyWith(boxShadow: shadows),
  _ => decoration,
};
