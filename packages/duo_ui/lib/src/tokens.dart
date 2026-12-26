import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart' show FColors, FTheme, FThemeData;
import 'package:theme_files/theme_files.dart';

import 'theme_resolve.dart' show defaultLook;
import 'theme_styles.dart' show shadowLayers;
import 'ui_colors.dart';

/// What components need beyond forui's theme (internal DESIGN §3), derived from it: the spacing (times
/// the Size option's scale), shadcn/ui's other colours, the theme's shadows and corners, named
/// colours, the highlight and link colours, the frame's and the Terminal's. Everything else comes
/// from `context.theme` (colours, typography, radii); widgets never use literal colours or sizes.
/// An app adds its own tokens as extensions on this class. `context.tokens` makes one per theme on
/// screen and keeps it: what is worked out from the theme is worked out once.
@immutable
class DuoTokens {
  DuoTokens(this.forui, {this.scaling = 1, this.look});

  /// forui's theme, as `appTheme` made it for the platform and the Appearance options.
  final FThemeData forui;

  /// The theme on screen (`resolveTheme`, [ThemeLook]): its note text, the note's colours,
  /// callouts' and canvas cards'; null for the default's.
  final ThemeDoc? look;

  /// [look]'s colours in forui's brightness (a paper canvas's page in the other one too): a theme
  /// resolved has them all; forui's own theme (a test's) gets them worked out from its colours.
  late final Map<String, int> palette = _palette();

  Map<String, int> _palette() {
    final mode = isDark ? ThemeBrightness.dark : ThemeBrightness.light;
    final own = look?.colors(mode) ?? const <String, int>{};
    if (own.containsKey('barText')) return own;
    return deriveTheme({
      'background': colors.background.toARGB32(),
      'foreground': colors.foreground.toARGB32(),
      'primary': colors.primary.toARGB32(),
      ...own,
    }, mode).colors;
  }

  /// The palette's [key] (one of `ColorSlots.all`); [fallback] where it has none.
  Color color(String key, {Color? fallback}) => switch (palette[key]) {
    final argb? => Color(argb),
    null => fallback ?? colors.primary,
  };

  /// 1.25 with touch sizes (iOS and iPadOS by default), 1 with the desktop's (the Mac): the
  /// nearest [SizeScale]'s.
  final double scaling;

  FColors get colors => forui.colors;
  bool get isDark => colors.brightness == Brightness.dark;

  /// shadcn/ui's colours forui's lack (the popover, the accent, the input, the ring, the side
  /// columns'), the theme's where shadcn/ui puts them.
  late final UiColors ui = UiColors(colors, palette);

  /// The theme's shadow of [size] in this mode (Tailwind's for the
  /// app's own): a switch's thumb `xs2`, cards `sm`, menus `md`, dialogs `lg`, windows and
  /// sheets `xl2` (FILE_FORMATS.md).
  List<BoxShadow> shadow(ShadowSize size) =>
      shadowLayers(look?.shadowIn(isDark ? ThemeBrightness.dark : ThemeBrightness.light), size);

  /// How the theme's spacing unit scales the gaps and padding (`spacingScale`: 1 at
  /// the app's own).
  double get space => (look?.spacing ?? 4) / 4;

  late final NamedColors named = NamedColors(colors.brightness, theme: _hues());

  /// The palette; on the frame its hues in a light read there (a late to-do's red on a dark frame by day).
  Map<String, int> _hues() {
    final page = palette['background'], ground = colors.background.toARGB32();
    if (page == null || page == ground) return palette;
    return {
      ...palette,
      for (final key in [for (final hue in ColorSlots.hues) 'hue.$hue', 'mutedForeground'])
        key: reach(color(key).toARGB32(), [ground], 4.5),
    };
  }

  /// `==highlight==` and `<mark>` behind text.
  Color get highlight => color('highlight');

  /// Links, wikilinks and embeds in a note; on the frame (a Recent card) in a light read there.
  late final Color link = _link();

  Color _link() {
    final own = color('link'), page = palette['background'], ground = colors.background.toARGB32();
    if (page == null || page == ground) return own;
    return Color(reach(own.toARGB32(), [ground, colors.card.toARGB32()], 4.5));
  }

  /// Marks that aren't read (3 to 1): a missing link, a paler one of two things, an empty state's
  /// drawing.
  Color get faint => color('faint');

  /// Ink of what can't be pressed now.
  Color get greyed => colors.mutedForeground.withValues(alpha: 0.5);

  /// Behind a tag.
  Color get tag => color('tag');

  /// Behind selected text: opaque, the text on it readable.
  Color get selection => color('selection');

  /// A row of the frame (the sidebar) under the pointer; its quiet text.
  Color get frameHover => color('frameHover');
  Color get frameMuted => color('frameMuted');

  /// A quiet mark of [of] on the page: a tint the text over it stays readable on ([strong]: a picked
  /// thing among others).
  Color wash(Color of, {bool strong = false}) =>
      Color.alphaBlend(of.withValues(alpha: (isDark ? 0.16 : 0.09) + (strong ? 0.05 : 0)), colors.background);

  /// The space between items: 8 × scaling × the theme's [space]. The app's other spacings are
  /// its multiples and halves (`gap * 1.5`, `gap / 2`), so the Size option and the theme's
  /// spacing reach them all.
  double get gap => 8 * scaling * space;

  /// The padding around content (a page's margin): 16 × scaling × the theme's [space].
  double get padding => 16 * scaling * space;

  /// Where a page's name and its words start from its side: a note's, To-do's title on a phone.
  double get pageStart => gap * 2.5;

  /// The theme's roundness (Appearance › Corners): 1 forui's own, 0 square, 2 the roundest.
  double get roundness => look?.radius ?? 1;

  /// The corner of a capsule [extent] across its short side (the screens' bar, a switch): half of
  /// it, a capsule, at the default roundness and rounder; less on a squarer theme, square with
  /// none.
  Radius capsule(double extent) => Radius.circular(extent / 2 * _pillness);

  /// How much of a pill a pill is: all of one at the default theme's roundness and rounder.
  double get _pillness => (roundness / _defaultRoundness).clamp(0.0, 1.0);
  static final _defaultRoundness = defaultLook.radius ?? 1;

  /// A pill of any size whose corners follow the theme's as [capsule] does: a capsule at the
  /// default roundness and rounder, square with none.
  ShapeBorder pill({BorderSide side = BorderSide.none}) =>
      ShapeBorder.lerp(StadiumBorder(side: side), RoundedRectangleBorder(side: side), 1 - _pillness)!;

  /// A chart's colours in turn: the theme's five, then the same five halfway to the page's colour,
  /// for a pie of more slices.
  late final List<Color> chartColors = [
    for (final key in ColorSlots.charts) color(key),
    for (final key in ColorSlots.charts) Color.lerp(color(key), colors.background, 0.5)!,
  ];

  /// A corner of [radius] at forui's own roundness, scaled by the theme's (Corners).
  Radius corner(double radius) => Radius.circular(radius * scaling * roundness);

  /// A corner of [radius] at the theme's roundness, not grown by the Size option: a mark drawn at
  /// its own size (a calendar's event, a colour's dot, a match's highlight) or in a canvas's world.
  Radius cornerAt(double radius) => Radius.circular(radius * roundness);

  /// Text or an icon on [fill] (an event's colour, a folder's): white, or a dark ink in the fill's
  /// own hue, whichever can be read.
  Color onFill(Color fill) => Color(inkOn(fill.toARGB32()));

  /// The side columns' surface (the sidebar, the inspector, a phone's drawer): the theme's sidebar
  /// colour (shadcn/ui's `--sidebar`).
  Color get sidebarBackground => ui.sidebar;

  /// Under a window inside the app (Settings' on a big screen, internal DESIGN §8) and a sheet or
  /// drawer: the theme's `shadow-2xl` (Tailwind's for the app's own: 25 down, 50 blur, -12
  /// spread, black at 25 %), scaled.
  late final List<BoxShadow> windowShadow = [
    for (final s in shadow(ShadowSize.xl2))
      BoxShadow(
        color: s.color,
        offset: s.offset * scaling,
        blurRadius: s.blurRadius * scaling,
        spreadRadius: s.spreadRadius * scaling,
      ),
  ];
}

/// The tokens made for each forui theme, by the theme (a new one each time the theme changes,
/// every frame of its fade): one per scale and look, the last asked.
final _made = Expando<DuoTokens>('tokens');

extension DuoTokensContext on BuildContext {
  /// The tokens for the nearest forui theme, made once for it ([DuoTokens]).
  DuoTokens get tokens {
    final forui = FTheme.of(this), scaling = SizeScale.of(this), look = ThemeLook.maybeOf(this);
    final made = _made[forui];
    if (made != null && made.scaling == scaling && identical(made.look, look)) return made;
    return _made[forui] = DuoTokens(forui, scaling: scaling, look: look);
  }

  /// One physical pixel.
  double get hairline {
    final ratio = MediaQuery.devicePixelRatioOf(this);
    return 1 / (ratio < 1 ? 1 : ratio);
  }
}

/// The Size option's scale for the app's spacing and the shell's sizes (`sizeScaling`), beside
/// forui's theme (the app's builder puts it there). forui keeps no touch flag in its theme
/// data, and its extensions are Material's `ThemeExtension`, which the app doesn't import.
class SizeScale extends InheritedWidget {
  const SizeScale({super.key, required this.scaling, required super.child});

  final double scaling;

  /// The nearest scale; 1 without one (a test with forui's own theme).
  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SizeScale>()?.scaling ?? 1;

  @override
  bool updateShouldNotify(SizeScale oldWidget) => scaling != oldWidget.scaling;
}

/// The theme on screen beside forui's theme (the app's builder puts it there): what forui's
/// theme has no place for (the note's text and colours, callouts', canvas cards'), for
/// [DuoTokens]. Both modes, so a page in the other brightness finds its own.
class ThemeLook extends InheritedWidget {
  const ThemeLook({super.key, required this.doc, required super.child});

  final ThemeDoc doc;

  /// The nearest look; null without one (a test with forui's own theme: the defaults).
  static ThemeDoc? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ThemeLook>()?.doc;

  @override
  bool updateShouldNotify(ThemeLook oldWidget) => doc != oldWidget.doc;
}

/// Colours for meanings forui's don't name: the theme's eight hues (callouts, canvas cards, folders,
/// events), each worked out for its page ([theme], the palette in [brightness]); the default theme's
/// where it has none.
@immutable
class NamedColors {
  const NamedColors(this.brightness, {this.theme = const {}});

  final Brightness brightness;

  /// The theme's colours in [brightness], by their key in a theme file.
  final Map<String, int> theme;

  Color _of(String key) => Color(
    theme[key] ??
        defaultLook.colors(
          brightness == Brightness.dark ? ThemeBrightness.dark : ThemeBrightness.light,
        )[key]!,
  );

  /// A callout of [type] (one of Obsidian's 13, `ColorSlots.calloutTypes`).
  Color callout(String type) => _of('callout.$type');

  /// A part of code: `keyword`, `string`, `number`, `function` or `type`.
  Color code(String part) => _of('code.$part');

  /// JSON Canvas' preset [n] (1–6).
  Color canvas(int n) => _of('canvas.$n');

  Color get red => _of('hue.red');
  Color get orange => _of('hue.orange');
  Color get yellow => _of('hue.yellow');
  Color get green => _of('hue.green');
  Color get teal => _of('hue.teal');
  Color get cyan => _of('hue.cyan');
  Color get blue => _of('hue.blue');
  Color get purple => _of('hue.purple');
  Color get gray => _of('mutedForeground');
}

/// Where a window's width changes its layout.
abstract final class Breakpoints {
  /// Window width (logical pixels) from which a side column sits beside the page: the unfolded
  /// Duo (951), an iPad in full screen (834 and up), an iPhone in landscape and most Mac
  /// windows. Narrower is compact: an iPhone, the folded Duo (461), the unfolded Duo turned
  /// sideways (669), an iPad in Split View halves (≤ 595) or Slide Over (320).
  static const double regular = 700;

  /// Whether a window [width] wide is compact: side columns lie under the page.
  static bool isCompact(double width) => width < regular;
}
