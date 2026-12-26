import 'color_slots.dart';
import 'hex_color.dart';
import 'theme_shadow.dart';

/// Which of a theme's two palettes.
enum ThemeBrightness { light, dark }

/// The font families: the controls', a note's text and headings', code's, and the theme's
/// serif (a note's text when Appearance › Note text is Serif). A family the app bundles or
/// the vault keeps (`.noteduo/fonts/`) by its name, or `System`; null for the theme below's.
final class ThemeFonts {
  const ThemeFonts({this.app, this.note, this.code, this.serif});

  final String? app, note, code, serif;

  ThemeFonts over(ThemeFonts base) => ThemeFonts(
    app: app ?? base.app,
    note: note ?? base.note,
    code: code ?? base.code,
    serif: serif ?? base.serif,
  );

  bool get isEmpty => app == null && note == null && code == null && serif == null;

  /// The families named, none twice.
  Set<String> get names => {?app, ?note, ?code, ?serif};

  ThemeFonts copyWith({String? app, String? note, String? code, String? serif}) => ThemeFonts(
    app: app ?? this.app,
    note: note ?? this.note,
    code: code ?? this.code,
    serif: serif ?? this.serif,
  );

  Map<String, Object?> toJson() => {'app': ?app, 'code': ?code, 'note': ?note, 'serif': ?serif};

  factory ThemeFonts.fromJson(Object? json) {
    String? s(String key) =>
        json is Map && json[key] is String && (json[key] as String).isNotEmpty ? json[key] as String : null;
    return ThemeFonts(app: s('app'), note: s('note'), code: s('code'), serif: s('serif'));
  }

  @override
  bool operator ==(Object other) => other is ThemeFonts && '${other.toJson()}' == '${toJson()}';

  @override
  int get hashCode => '${toJson()}'.hashCode;
}

/// The colour of a note's headings.
enum HeadingColor { text, accent }

/// A note's text: its size (times the body's), line height, headings' size (times theirs),
/// weight and colour. null for the theme below's.
final class ThemeText {
  const ThemeText({this.size, this.lineHeight, this.headingSize, this.headingWeight, this.headingColor});

  final double? size, lineHeight, headingSize;
  final int? headingWeight;
  final HeadingColor? headingColor;

  ThemeText over(ThemeText base) => ThemeText(
    size: size ?? base.size,
    lineHeight: lineHeight ?? base.lineHeight,
    headingSize: headingSize ?? base.headingSize,
    headingWeight: headingWeight ?? base.headingWeight,
    headingColor: headingColor ?? base.headingColor,
  );

  bool get isEmpty => toJson().isEmpty;

  ThemeText copyWith({
    double? size,
    double? lineHeight,
    double? headingSize,
    int? headingWeight,
    HeadingColor? headingColor,
  }) => ThemeText(
    size: size ?? this.size,
    lineHeight: lineHeight ?? this.lineHeight,
    headingSize: headingSize ?? this.headingSize,
    headingWeight: headingWeight ?? this.headingWeight,
    headingColor: headingColor ?? this.headingColor,
  );

  Map<String, Object?> toJson() => {
    'headingColor': ?headingColor?.name,
    'headingSize': ?headingSize,
    'headingWeight': ?headingWeight,
    'lineHeight': ?lineHeight,
    'size': ?size,
  };

  factory ThemeText.fromJson(Object? json) {
    double? n(String key, double min, double max) => switch (json is Map ? json[key] : null) {
      final num v => v.toDouble().clamp(min, max),
      _ => null,
    };
    final weight = n('headingWeight', 100, 900);
    return ThemeText(
      size: n('size', 0.5, 3),
      lineHeight: n('lineHeight', 1, 3),
      headingSize: n('headingSize', 0.5, 3),
      headingWeight: weight == null ? null : (weight / 100).round() * 100,
      headingColor: HeadingColor.values
          .where((c) => json is Map && c.name == json['headingColor'])
          .firstOrNull,
    );
  }
}

/// A theme, whole (a theme file, a built-in) or in part (the user's changes on top of one):
/// each value null or missing is the theme below's ([over]).
final class ThemeDoc {
  const ThemeDoc({
    this.name,
    this.source,
    this.light = const {},
    this.dark = const {},
    this.radius,
    this.border,
    this.shadow,
    this.darkShadow,
    this.fonts = const ThemeFonts(),
    this.darkFonts = const ThemeFonts(),
    this.text = const ThemeText(),
    this.tracking,
    this.spacing,
  });

  final String? name, source;

  /// Colours by their [ColorSlots] key, as `0xAARRGGBB`.
  final Map<String, int> light, dark;

  /// The corners, times forui's (1: a field's 10 pt; 0 square).
  final double? radius;

  /// Borders' width in points.
  final double? border;

  /// The shadow; [darkShadow] dark mode's where it differs.
  final ThemeShadow? shadow, darkShadow;

  /// The fonts; [darkFonts] dark mode's where they differ (each family over [fonts]').
  final ThemeFonts fonts, darkFonts;

  final ThemeText text;

  /// The letter spacing of all text in em.
  final double? tracking;

  /// The spacing unit in points (4 the app's own).
  final double? spacing;

  Map<String, int> colors(ThemeBrightness brightness) => brightness == ThemeBrightness.dark ? dark : light;

  /// The fonts in [brightness]: dark mode's over the light's.
  ThemeFonts fontsIn(ThemeBrightness brightness) =>
      brightness == ThemeBrightness.dark ? darkFonts.over(fonts) : fonts;

  /// The shadow in [brightness]: dark mode's, else the light's.
  ThemeShadow? shadowIn(ThemeBrightness brightness) =>
      brightness == ThemeBrightness.dark ? darkShadow ?? shadow : shadow;

  /// This over [base]: each value this has, else [base]'s; the name and source this one's.
  ThemeDoc over(ThemeDoc base) => ThemeDoc(
    name: name ?? base.name,
    source: source ?? base.source,
    light: {...base.light, ...light},
    dark: {...base.dark, ...dark},
    radius: radius ?? base.radius,
    border: border ?? base.border,
    // A theme's own shadow covers a dark one below it (it was set for both modes).
    shadow: shadow ?? base.shadow,
    darkShadow: darkShadow ?? (shadow != null ? null : base.darkShadow),
    fonts: fonts.over(base.fonts),
    darkFonts: _darkFontsOver(base),
    text: text.over(base.text),
    tracking: tracking ?? base.tracking,
    spacing: spacing ?? base.spacing,
  );

  /// Dark mode's fonts over [base]: a family this sets for both modes covers a dark one below.
  ThemeFonts _darkFontsOver(ThemeDoc base) {
    String? pick(String? own, String? both, String? below) => own ?? (both != null ? null : below);
    return ThemeFonts(
      app: pick(darkFonts.app, fonts.app, base.darkFonts.app),
      note: pick(darkFonts.note, fonts.note, base.darkFonts.note),
      code: pick(darkFonts.code, fonts.code, base.darkFonts.code),
      serif: pick(darkFonts.serif, fonts.serif, base.darkFonts.serif),
    );
  }

  /// This with colour [key] in [brightness] set to [argb], or taken out (null).
  ThemeDoc withColor(ThemeBrightness brightness, String key, int? argb) {
    Map<String, int> set(Map<String, int> colors) => {...colors}
      ..remove(key)
      ..addAll({key: ?argb});
    return copyWith(
      light: brightness == ThemeBrightness.light ? set(light) : light,
      dark: brightness == ThemeBrightness.dark ? set(dark) : dark,
    );
  }

  /// A copy; a value can only be set here, [without] takes it out.
  ThemeDoc copyWith({
    String? name,
    String? source,
    Map<String, int>? light,
    Map<String, int>? dark,
    double? radius,
    double? border,
    ThemeShadow? shadow,
    ThemeShadow? darkShadow,
    ThemeFonts? fonts,
    ThemeFonts? darkFonts,
    ThemeText? text,
    double? tracking,
    double? spacing,
  }) => ThemeDoc(
    name: name ?? this.name,
    source: source ?? this.source,
    light: light ?? this.light,
    dark: dark ?? this.dark,
    radius: radius ?? this.radius,
    border: border ?? this.border,
    shadow: shadow ?? this.shadow,
    darkShadow: darkShadow ?? this.darkShadow,
    fonts: fonts ?? this.fonts,
    darkFonts: darkFonts ?? this.darkFonts,
    text: text ?? this.text,
    tracking: tracking ?? this.tracking,
    spacing: spacing ?? this.spacing,
  );

  /// This with all of [text] in place of its own.
  ThemeDoc withText(ThemeText text) => copyWith(text: text);

  /// This with corners of [radius]; null: the theme below's.
  ThemeDoc withRadius(double? radius) => radius == null ? without(radius: true) : copyWith(radius: radius);

  /// This without the values named (the theme below's again).
  ThemeDoc without({
    bool radius = false,
    bool border = false,
    bool shadow = false,
    bool darkShadow = false,
    bool tracking = false,
    bool spacing = false,
  }) => ThemeDoc(
    name: name,
    source: source,
    light: light,
    dark: dark,
    radius: radius ? null : this.radius,
    border: border ? null : this.border,
    shadow: shadow ? null : this.shadow,
    darkShadow: darkShadow ? null : this.darkShadow,
    fonts: fonts,
    darkFonts: darkFonts,
    text: text,
    tracking: tracking ? null : this.tracking,
    spacing: spacing ? null : this.spacing,
  );

  bool get isEmpty => toJson().isEmpty;

  /// What this sets, as the file has it (no `format` or `version`: `themeFileJson` adds them).
  Map<String, Object?> toJson() {
    Map<String, String> hex(Map<String, int> colors) => {
      for (final e in colors.entries) e.key: hexOfArgb(e.value),
    };
    return {
      'border': ?border,
      if (dark.isNotEmpty) 'dark': hex(dark),
      if (!darkFonts.isEmpty) 'darkFonts': darkFonts.toJson(),
      'darkShadow': ?darkShadow?.toJson(),
      if (!fonts.isEmpty) 'fonts': fonts.toJson(),
      if (light.isNotEmpty) 'light': hex(light),
      'name': ?name,
      'radius': ?radius,
      'shadow': ?shadow?.toJson(),
      'source': ?source,
      'spacing': ?spacing,
      if (!text.isEmpty) 'text': text.toJson(),
      'tracking': ?tracking,
    };
  }

  /// Read leniently: an unknown colour key, a colour that isn't one, or a value out of range is
  /// left out (the theme below's).
  factory ThemeDoc.fromJson(Object? json) {
    if (json is! Map) return const ThemeDoc();
    Map<String, int> colors(Object? map) => {
      if (map is Map)
        for (final e in map.entries)
          if (ColorSlots.all.contains(e.key) && e.value is String)
            e.key as String: ?parseHexColor(e.value as String),
    };
    double? n(String key, double min, double max) => switch (json[key]) {
      final num v => v.toDouble().clamp(min, max),
      _ => null,
    };
    String? s(String key) =>
        json[key] is String && (json[key] as String).trim().isNotEmpty ? (json[key] as String).trim() : null;
    return ThemeDoc(
      name: s('name'),
      source: s('source'),
      light: colors(json['light']),
      dark: colors(json['dark']),
      radius: n('radius', 0, 4),
      border: n('border', 0, 4),
      shadow: ThemeShadow.fromJson(json['shadow']),
      darkShadow: ThemeShadow.fromJson(json['darkShadow']),
      fonts: ThemeFonts.fromJson(json['fonts']),
      darkFonts: ThemeFonts.fromJson(json['darkFonts']),
      text: ThemeText.fromJson(json['text']),
      tracking: n('tracking', minTracking, maxTracking),
      spacing: n('spacing', minSpacing, maxSpacing),
    );
  }

  /// The letter spacing's range in em, and the spacing unit's in points.
  static const minTracking = -0.1, maxTracking = 0.2, minSpacing = 2.0, maxSpacing = 8.0;

  @override
  bool operator ==(Object other) => other is ThemeDoc && _canonical(other.toJson()) == _canonical(toJson());

  @override
  int get hashCode => _canonical(toJson()).hashCode;
}

/// [json] as text with every map's keys sorted: equal documents, equal text.
String _canonical(Object? json) => switch (json) {
  final Map<String, Object?> map =>
    '{${[for (final k in map.keys.toList()..sort()) '$k:${_canonical(map[k])}'].join(',')}}',
  _ => '$json',
};
