import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart' show FColors;
import 'package:theme_files/theme_files.dart';

/// shadcn/ui's colours that forui's [FColors] has no place for (FILE_FORMATS.md), where shadcn/ui
/// puts them: `appTheme` gives forui's menus, fields, rows, sidebars and cards their own, and the
/// app's own surfaces read them from `context.tokens.ui`. A colour the theme lacks is its pair's
/// (`ColorSlots.fallbacks`: the popover a card's, the accent the secondary's, the sidebar the
/// background's).
@immutable
class UiColors {
  /// [colors] with [theme]'s own (a theme document's palette in the same brightness) over
  /// them, each missing one from its pair.
  factory UiColors(FColors colors, [Map<String, int> theme = const {}]) {
    final all = ColorSlots.withFallbacks({
      'background': colors.background.toARGB32(),
      'foreground': colors.foreground.toARGB32(),
      'card': colors.card.toARGB32(),
      'primary': colors.primary.toARGB32(),
      'primaryForeground': colors.primaryForeground.toARGB32(),
      'secondary': colors.secondary.toARGB32(),
      'secondaryForeground': colors.secondaryForeground.toARGB32(),
      'border': colors.border.toARGB32(),
      for (final key in _own) key: ?theme[key],
    });
    Color c(String key) => Color(all[key]!);
    return UiColors._(
      cardForeground: c('cardForeground'),
      popover: c('popover'),
      popoverForeground: c('popoverForeground'),
      accent: c('accent'),
      accentForeground: c('accentForeground'),
      input: c('input'),
      ring: c('ring'),
      sidebar: c('sidebar'),
      sidebarForeground: c('sidebarForeground'),
      sidebarPrimary: c('sidebarPrimary'),
      sidebarPrimaryForeground: c('sidebarPrimaryForeground'),
      sidebarAccent: c('sidebarAccent'),
      sidebarAccentForeground: c('sidebarAccentForeground'),
      sidebarBorder: c('sidebarBorder'),
      sidebarRing: c('sidebarRing'),
      sidebarMuted: switch (theme['frameMuted']) {
        final argb? => Color(argb),
        null => null,
      },
    );
  }

  const UiColors._({
    required this.cardForeground,
    required this.popover,
    required this.popoverForeground,
    required this.accent,
    required this.accentForeground,
    required this.input,
    required this.ring,
    required this.sidebar,
    required this.sidebarForeground,
    required this.sidebarPrimary,
    required this.sidebarPrimaryForeground,
    required this.sidebarAccent,
    required this.sidebarAccentForeground,
    required this.sidebarBorder,
    required this.sidebarRing,
    this.sidebarMuted,
  });

  /// The keys this reads from a theme: those forui's colours lack.
  static const _own = [
    'cardForeground',
    'popover',
    'popoverForeground',
    'accent',
    'accentForeground',
    'input',
    'ring',
    'sidebar',
    'sidebarForeground',
    'sidebarPrimary',
    'sidebarPrimaryForeground',
    'sidebarAccent',
    'sidebarAccentForeground',
    'sidebarBorder',
    'sidebarRing',
  ];

  /// Text on a card (Home's tiles, canvas cards, forui's cards).
  final Color cardForeground;

  /// Menus, the command palette, pickers' lists, toasts; their text.
  final Color popover, popoverForeground;

  /// A hovered, focused or picked row in menus and lists (and outline and ghost buttons
  /// hovered); its text.
  final Color accent, accentForeground;

  /// Text fields' and pickers' borders; an off switch's track.
  final Color input;

  /// The focus outline and a focused field's border.
  final Color ring;

  /// The side columns (the sidebar, the inspector, a phone's drawer): their surface, text,
  /// lit things, hovered or open rows, edge and focus outline.
  final Color sidebar, sidebarForeground, sidebarPrimary, sidebarPrimaryForeground;
  final Color sidebarAccent, sidebarAccentForeground, sidebarBorder, sidebarRing;

  /// Their quiet text (the engine's `frameMuted`); null: the page's.
  final Color? sidebarMuted;

  /// These on the frame, by [theme]'s colours worked out for it: a row lit there, a field's edge, a
  /// card's text; menus keep their own.
  UiColors onFrame(Map<String, int> theme) {
    Color c(String key, Color plain) => switch (theme[key]) {
      final argb? => Color(argb),
      null => plain,
    };
    return UiColors._(
      cardForeground: sidebarForeground,
      popover: popover,
      popoverForeground: popoverForeground,
      accent: c('frameHover', sidebarAccent),
      accentForeground: sidebarForeground,
      input: c('frameField', input),
      ring: sidebarRing,
      sidebar: sidebar,
      sidebarForeground: sidebarForeground,
      sidebarPrimary: sidebarPrimary,
      sidebarPrimaryForeground: sidebarPrimaryForeground,
      sidebarAccent: sidebarAccent,
      sidebarAccentForeground: sidebarAccentForeground,
      sidebarBorder: sidebarBorder,
      sidebarRing: sidebarRing,
      sidebarMuted: sidebarMuted,
    );
  }

  /// forui's colours for a menu's or a list's surface: the popover's, its rows lit in the
  /// accent.
  FColors popoverColors(FColors colors) =>
      rowColors(colors).copyWith(card: popover, foreground: popoverForeground);

  /// forui's colours for rows (items, tiles): hovered, pressed and picked ones in the accent
  /// (forui lights them in its secondary).
  FColors rowColors(FColors colors) =>
      colors.copyWith(secondary: accent, secondaryForeground: accentForeground);

  /// forui's colours for fields: their border the input's, focused the ring's.
  FColors fieldColors(FColors colors) => colors.copyWith(border: input, primary: ring);

  /// forui's colours for the side columns.
  FColors sidebarColors(FColors colors) => colors.copyWith(
    background: sidebar,
    foreground: sidebarForeground,
    primary: sidebarPrimary,
    primaryForeground: sidebarPrimaryForeground,
    secondary: sidebarAccent,
    secondaryForeground: sidebarAccentForeground,
    border: sidebarBorder,
    mutedForeground: sidebarMuted ?? colors.mutedForeground,
  );

  @override
  bool operator ==(Object other) =>
      other is UiColors &&
      other.cardForeground == cardForeground &&
      other.popover == popover &&
      other.popoverForeground == popoverForeground &&
      other.accent == accent &&
      other.accentForeground == accentForeground &&
      other.input == input &&
      other.ring == ring &&
      other.sidebar == sidebar &&
      other.sidebarForeground == sidebarForeground &&
      other.sidebarPrimary == sidebarPrimary &&
      other.sidebarPrimaryForeground == sidebarPrimaryForeground &&
      other.sidebarAccent == sidebarAccent &&
      other.sidebarAccentForeground == sidebarAccentForeground &&
      other.sidebarBorder == sidebarBorder &&
      other.sidebarRing == sidebarRing &&
      other.sidebarMuted == sidebarMuted;

  @override
  int get hashCode => Object.hash(
    cardForeground,
    popover,
    popoverForeground,
    accent,
    accentForeground,
    input,
    ring,
    sidebar,
    sidebarForeground,
    sidebarPrimary,
    sidebarPrimaryForeground,
    sidebarAccent,
    sidebarAccentForeground,
    sidebarBorder,
    sidebarRing,
    sidebarMuted,
  );
}
