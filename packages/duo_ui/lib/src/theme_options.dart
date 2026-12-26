import 'package:flutter/foundation.dart' show immutable, mapEquals;
import 'package:flutter/widgets.dart' show Brightness, Color;
import 'package:theme_files/theme_files.dart';

// What Appearance settings pick: the theme, the mode, the accent, the contrast, the user's changes,
// the size and haptics. The first value of each (or the one named Default) is the stock look: Duo at
// the platform's size.

/// Light, dark, or the device's.
enum AppearanceMode {
  system('System'),
  light('Light'),
  dark('Dark');

  const AppearanceMode(this.label);

  final String label;

  /// The brightness to draw in, given the device's.
  Brightness brightness(Brightness platform) => switch (this) {
    system => platform,
    light => Brightness.light,
    dark => Brightness.dark,
  };
}

/// The accent: the theme's own ([base]), one of seven hues, or a colour of the user's. A hue has a
/// colour for light pages and one for dark; what is made from it (links, the open tab) is worked out
/// to be read.
enum AccentColor {
  base('Theme’s Own', null),
  red('Red', 27),
  rose('Rose', 5),
  orange('Orange', 50),
  yellow('Yellow', 88),
  green('Green', 150),
  blue('Blue', 256),
  violet('Violet', 295),

  /// A colour of the user's ([ThemeOptions.accentColor]), the same in both modes.
  custom('Custom', null);

  const AccentColor(this.label, this._hue);

  final String label;
  final double? _hue;

  static final _light = {
    for (final a in values)
      if (a._hue case final hue?) a: Oklch(a == yellow ? 0.62 : 0.55, 0.17, hue).toArgb(),
  };
  static final _dark = {
    for (final a in values)
      if (a._hue case final hue?) a: Oklch(0.76, 0.13, hue).toArgb(),
  };

  /// The colour in [brightness]; null for [base] and [custom].
  Color? primary(Brightness brightness) => switch ((brightness == Brightness.dark ? _dark : _light)[this]) {
    final value? => Color(value),
    null => null,
  };
}

/// The size of controls and text: forui's touch sizes (bigger) or its desktop sizes.
enum SizeChoice {
  platform('Default'),
  touch('Touch'),
  desktop('Desktop');

  const SizeChoice(this.label);

  final String label;

  /// Whether to use touch sizes on a device that [isTouchDevice] (iOS, iPadOS) or not (the Mac).
  bool touchSizes({required bool isTouchDevice}) => switch (this) {
    platform => isTouchDevice,
    touch => true,
    desktop => false,
  };
}

/// How much bigger or smaller than [SizeChoice]'s sizes the app is drawn (Appearance › Scale):
/// forui's text, fields, rows and buttons and the app's spacing, laid out again at the step (sharp,
/// not a zoom).
enum ScaleChoice {
  x80(0.8),
  x90(0.9),
  x100(1),
  x110(1.1),
  x125(1.25);

  const ScaleChoice(this.factor);

  final double factor;

  /// The step as the user reads it: 80%, 100%.
  String get label => '${(factor * 100).round()}%';
}

/// A note's text (Appearance › Note text): the theme's note font, or its serif
/// (`fonts.serif`).
enum NoteText {
  sans('Sans'),
  serif('Serif');

  const NoteText(this.label);

  final String label;
}

/// Where the look starts from (`appearance.json`'s `theme`): the default (Duo), a built-in theme or
/// one of the vault's.
const defaultThemeId = 'default';

/// What the user changed on a theme: they belong to it, and come back with it.
typedef ThemeChanges = ({AccentColor accent, int? accentColor, ThemeDoc custom});

/// Everything Settings › Appearance chooses. The defaults are the stock look in the device's
/// light or dark mode.
@immutable
final class ThemeOptions {
  const ThemeOptions({
    this.mode = AppearanceMode.system,
    this.theme = defaultThemeId,
    this.accent = AccentColor.base,
    this.accentColor,
    this.custom = const ThemeDoc(),
    this.contrast = ThemeContrast.normal,
    this.kept = const {},
    this.noteText = NoteText.sans,
    this.size = SizeChoice.platform,
    this.scale = ScaleChoice.x100,
    this.haptics = true,
  });

  final AppearanceMode mode;

  /// [defaultThemeId], `builtin:<id>` or `vault:<id>` (FILE_FORMATS.md "Appearance").
  final String theme;
  final AccentColor accent;

  /// The [AccentColor.custom] colour, `0xFFRRGGBB`.
  final int? accentColor;

  /// What the user changed on top of the theme (its colours, corners and fonts, the note's text).
  final ThemeDoc custom;

  /// How far text stands from the page, in every theme.
  final ThemeContrast contrast;

  /// The changes made on the themes not in use, by theme id.
  final Map<String, ThemeChanges> kept;

  /// A note's text in the theme's note font or its serif.
  final NoteText noteText;

  /// The device's: the size of controls and text, and whether controls tap back.
  final SizeChoice size;
  final ScaleChoice scale;
  final bool haptics;

  /// The accent picked in [brightness]; null for the theme's own.
  int? accentIn(ThemeBrightness brightness) => accent == AccentColor.custom
      ? accentColor
      : accent.primary(brightness == ThemeBrightness.dark ? Brightness.dark : Brightness.light)?.toARGB32();

  /// Whether the user changed anything on the theme in use (the note's text sizes are theirs in every
  /// theme).
  bool get changed => accent != AccentColor.base || !_changes.custom.isEmpty;

  /// The changes that belong to the theme in use.
  ThemeChanges get _changes => (
    accent: accent,
    accentColor: accentColor,
    custom: custom.withText(
      ThemeText(
        headingSize: custom.text.headingSize,
        headingWeight: custom.text.headingWeight,
        headingColor: custom.text.headingColor,
      ),
    ),
  );

  /// Theme [id] picked: the changes made on the one before stay with it ([kept]), the ones made on
  /// [id] come back. The mode, the contrast, the note's text and the device's options stay.
  ThemeOptions themed(String id) {
    if (id == theme) return this;
    final own = kept[id];
    return _with(id, own, {
      for (final MapEntry(:key, :value) in kept.entries)
        if (key != id) key: value,
      if (changed) theme: _changes,
    });
  }

  /// Without the changes made on the theme in use.
  ThemeOptions unchanged() => _with(theme, null, kept);

  /// Without the changes kept for theme [id] (it was deleted), the default in its place if it was in
  /// use.
  ThemeOptions without(String id) {
    final next = theme == id ? themed(defaultThemeId) : this;
    return next._with(next.theme, next._changes, {...next.kept}..remove(id));
  }

  ThemeOptions _with(String theme, ThemeChanges? changes, Map<String, ThemeChanges> kept) {
    final own = changes?.custom ?? const ThemeDoc();
    return ThemeOptions(
      mode: mode,
      theme: theme,
      accent: changes?.accent ?? AccentColor.base,
      accentColor: changes?.accentColor,
      custom: own.withText(own.text.copyWith(size: custom.text.size, lineHeight: custom.text.lineHeight)),
      contrast: contrast,
      kept: kept,
      noteText: noteText,
      size: size,
      scale: scale,
      haptics: haptics,
    );
  }

  ThemeOptions copyWith({
    AppearanceMode? mode,
    String? theme,
    AccentColor? accent,
    int? accentColor,
    ThemeDoc? custom,
    ThemeContrast? contrast,
    NoteText? noteText,
    SizeChoice? size,
    ScaleChoice? scale,
    bool? haptics,
  }) => ThemeOptions(
    mode: mode ?? this.mode,
    theme: theme ?? this.theme,
    accent: accent ?? this.accent,
    accentColor: accentColor ?? this.accentColor,
    custom: custom ?? this.custom,
    contrast: contrast ?? this.contrast,
    kept: kept,
    noteText: noteText ?? this.noteText,
    size: size ?? this.size,
    scale: scale ?? this.scale,
    haptics: haptics ?? this.haptics,
  );

  /// As saved in the device preferences: the look ([toVaultJson]) and the device's options.
  Map<String, Object?> toJson() => {
    ...toVaultJson(),
    'version': '2',
    'size': size.name,
    if (scale != ScaleChoice.x100) 'scale': scale.name,
    if (!haptics) 'haptics': false,
  }..removeWhere((_, value) => value == null);

  /// Read back from [json]; an unknown or missing name is that option's default. A save from
  /// before forui (no version: shadcn's options) keeps only its mode and an accent the list
  /// still has.
  factory ThemeOptions.fromJson(Map<String, Object?> json) {
    final look = const ThemeOptions().withVaultLook(json);
    return look.copyWith(
      size: SizeChoice.values.where((v) => v.name == json['size']).firstOrNull,
      scale: ScaleChoice.values.where((v) => v.name == json['scale']).firstOrNull,
      haptics: json['haptics'] != false,
    );
  }

  /// The look as the vault keeps it (`.noteduo/appearance.json`, FILE_FORMATS.md): all but the
  /// size and haptics, which are the device's. A value that is the default is written as null
  /// (`VaultAppearance.save` takes the key out).
  Map<String, Object?> toVaultJson() => {
    ..._json(_changes),
    'contrast': contrast == ThemeContrast.normal ? null : contrast.name,
    'custom': custom.isEmpty ? null : custom.toJson(),
    'kept': kept.isEmpty
        ? null
        : {
            for (final MapEntry(:key, :value) in kept.entries)
              key: _json(value)..removeWhere((_, v) => v == null),
          },
    'mode': mode.name,
    'noteText': noteText == NoteText.sans ? null : noteText.name,
    'theme': theme == defaultThemeId ? null : theme,
    'version': 2,
  };

  static Map<String, Object?> _json(ThemeChanges c) => {
    'accent': c.accent.name,
    'accentColor': c.accent == AccentColor.custom && c.accentColor != null ? hexOfArgb(c.accentColor!) : null,
    'custom': c.custom.isEmpty ? null : c.custom.toJson(),
  };

  static ThemeChanges _changesFrom(Map<Object?, Object?> json) {
    final color = switch (json['accentColor']) {
      final String hex => parseHexColor(hex),
      _ => null,
    };
    final accent = _pick(AccentColor.values, json['accent'], AccentColor.base);
    return (
      accent: accent == AccentColor.custom && color == null ? AccentColor.base : accent,
      accentColor: color == null ? null : 0xFF000000 | color,
      custom: ThemeDoc.fromJson(json['custom']),
    );
  }

  static T _pick<T extends Enum>(List<T> values, Object? name, T fallback) =>
      values.where((v) => v.name == name).firstOrNull ?? fallback;

  /// These options with the look a vault keeps ([toVaultJson]); the size and haptics stay. An
  /// option the file lacks or names unknown takes its default, as in [ThemeOptions.fromJson].
  ThemeOptions withVaultLook(Map<String, Object?> json) {
    const d = ThemeOptions();
    final changes = _changesFrom(json);
    return ThemeOptions(
      mode: _pick(AppearanceMode.values, json['mode'], d.mode),
      theme: switch (json['theme']) {
        final String id when id.isNotEmpty => id,
        _ => defaultThemeId,
      },
      accent: changes.accent,
      accentColor: changes.accentColor,
      custom: changes.custom,
      contrast: _pick(ThemeContrast.values, json['contrast'], d.contrast),
      kept: {
        if (json['kept'] case final Map<Object?, Object?> kept)
          for (final MapEntry(:key, :value) in kept.entries)
            if (key is String && value is Map) key: _changesFrom(value),
      },
      noteText: _pick(NoteText.values, json['noteText'], d.noteText),
      size: size,
      scale: scale,
      haptics: haptics,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThemeOptions &&
      (
            other.mode,
            other.theme,
            other.accent,
            other.accentColor,
            other.custom,
            other.contrast,
            other.noteText,
            other.size,
            other.scale,
            other.haptics,
          ) ==
          (mode, theme, accent, accentColor, custom, contrast, noteText, size, scale, haptics) &&
      mapEquals(other.kept, kept);

  @override
  int get hashCode => Object.hash(
    mode,
    theme,
    accent,
    accentColor,
    custom,
    contrast,
    kept.length,
    noteText,
    size,
    scale,
    haptics,
  );
}
