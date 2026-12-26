import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:theme_files/theme_files.dart';

/// The app shell's colours beside the components' tokens: tabs, the page's bar, drop zones,
/// a phone's drawer, and the shell's sizes ([metrics]). The colours are the theme's frame
/// (FILE_FORMATS.md, internal 1256): a theme sets them, else they are made from its accent
/// over its page (`deriveTheme`).
extension ShellTokens on DuoTokens {
  ShellMetrics get metrics => ShellMetrics(scaling);

  /// Behind a folder (or the Files header) while a dragged row is over it.
  Color get dropHighlight => color('dropTarget');

  /// A tab's folder: the frame tinted with the accent; the row behind them is the plain frame.
  Color get tab => color('tab');

  /// The open tab's folder: a stronger tint of the accent.
  Color get activeTab => color('activeTab');

  /// The page's bar (its name, ← →, its buttons): the open tab's tint, so the tab flows into it
  /// as one sheet.
  Color get pageBar => activeTab;

  /// The accent on the bar and the open tab, and a closed tab's quiet text; the bar's own text and
  /// quiet text come with it ([ThemeSurface.bar]), on the side you aren't in too.
  Color get barAccent => color('barAccent');
  Color get barText => color('barText');
  Color get barMuted => color('barMuted');
  Color get tabMuted => color('tabMuted');

  /// The outline of the open tab and the page's bar, one sheet: the tab's edge, the line its
  /// feet flow into and the line under the bar (drawn as one, so its borders match).
  /// The accent, light, and opaque so it is the same colour over every surface.
  Color get pageEdge => color('tabEdge');

  /// The open tab and the bar of the side you are not in, with two side by side: a grey, so the
  /// accent always says where you are. Its other tabs [idleRest], its outline [idleEdge].
  Color get idleTab => color('idleTab');
  Color get idleRest => Color.lerp(color('background'), idleTab, 0.5)!;
  Color get idleEdge => color('border');

  /// Where a tab dragged out of the strip would land: the accent, faint, and its edge.
  Color get dropZone => color('dropZone');
  Color get dropZoneEdge => color('dropZoneEdge');

  /// A shadow's colour where a page meets what it covers (the editor's sticky parts).
  Color get revealShade => color('shade');

  /// A phone's sidebar drawer (internal 1076): the page's dim beside it (black at 28 %) and the
  /// drawer's shadow (40 blur, black at 18 %; a theme's own shadow: a sheet's, [windowShadow]).
  Color get drawerScrim => color('scrim');
  List<BoxShadow> get drawerShadow =>
      switch (look?.shadowIn(isDark ? ThemeBrightness.dark : ThemeBrightness.light)) {
        final own? when !own.isDefault => windowShadow,
        _ => [BoxShadow(color: const Color(0xff000000).withValues(alpha: 0.18), blurRadius: 40)],
      };
}

/// Sizes of the shell's own layout, in points times the Size option's scale (internal DESIGN §3).
@immutable
class ShellMetrics {
  const ShellMetrics(this.scaling);

  final double scaling;

  /// The sidebar column (shadcn/ui's 16rem), also the floating outline panel.
  double get columnWidth => 256 * scaling;

  /// The sidebar's narrowest and widest when dragged in a regular window (the default is
  /// the narrowest); dragged narrower than that, it folds away.
  double get sidebarMinWidth => 200 * scaling;
  double get sidebarMaxWidth => 400 * scaling;

  /// The page's narrowest beside both side columns: a window narrower than the two columns
  /// and this shows one at a time ([fitsBothColumns]).
  double get pageMinWidth => 400 * scaling;

  /// Whether a regular window [width] wide has room for the sidebar and the inspector side
  /// by side (at their default width) and a page: the unfolded Duo (951) and an iPad in
  /// portrait don't, an iPad in landscape and most Mac windows do.
  bool fitsBothColumns(double width) => width >= 2 * columnWidth + pageMinWidth;

  /// The narrowest side of the page with two side by side (300 with touch sizes): a page
  /// narrower than two of them shows one side at a time ([fitsTwoPanes]).
  double get paneMinWidth => 240 * scaling;

  /// Whether a page [width] wide shows two sides side by side (and a tab dragged out of the
  /// strip can make them): the unfolded Duo beside its sidebar (630 at touch sizes), an iPad in
  /// landscape, or upright with its sidebar folded, a Mac window; not an iPhone upright, the
  /// folded Duo, or an iPad upright beside its sidebar (513). A compact window or a phone's
  /// screen never shows two (`PaneSplit`, [isPhoneScreen]).
  bool fitsTwoPanes(double width) => width >= 2 * paneMinWidth + 1;

  /// The strip along the page's edges where a swipe reveals the compact sidebar or inspector:
  /// a thumb wide (50 with touch sizes; a thinner strip was hard to hit). It only takes a swipe
  /// toward the side, so a scroll the other way starting there still scrolls.
  double get pageEdgeSwipeWidth => 40 * scaling;

  /// The page header under the tabs.
  double get headerHeight => 40 * scaling;

  /// Tabs shrink evenly to fit the strip down to this width, then the strip scrolls.
  double tabMinWidth({required bool compact}) => (compact ? 96 : 120) * scaling;

  /// The widest a tab gets when few are open.
  double get tabMaxWidth => 200 * scaling;

  /// Window width from which the sidebar sits beside the tabs ([Breakpoints.regular]).
  static const double regularBreakpoint = Breakpoints.regular;

  /// Whether a window [width] wide is compact: the sidebar lies under the page.
  static bool isCompact(double width) => Breakpoints.isCompact(width);

  /// The shortest side a screen bigger than a phone's has: the unfolded Duo (669), an iPad
  /// (744 and up), a Mac's screen; an iPhone has about 375–440.
  static const double phoneScreenMax = 500;

  /// Whether a [screen] (the display, in logical pixels, not the window) is a phone's: an
  /// iPhone, turned either way. The page shows one side there however wide it is.
  static bool isPhoneScreen(Size screen) => screen.shortestSide < phoneScreenMax;

  /// The shortest side of the smallest iPad's screen (the mini's, 744), with a little room.
  static const double tabletScreenMin = 740;

  /// Whether [screen] is the unfolded Duo's, on iOS: bigger than a phone's, smaller than any
  /// iPad's (its shortest side 669). Its corners are rounded as a phone's, more than its safe
  /// area allows for at the top of a page meeting the screen's side (`AdaptiveShell`).
  static bool isDuoScreen(Size screen, TargetPlatform platform) =>
      platform == TargetPlatform.iOS &&
      screen.shortestSide >= phoneScreenMax &&
      screen.shortestSide < tabletScreenMin;

  /// The note column's width (internal DESIGN §4: the page width setting's default, Small).
  static const double pageWidth = PageColumn.maxWidth;
}
