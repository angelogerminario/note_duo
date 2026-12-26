import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'chrome_button.dart';
import 'dimmed_routes.dart';
import 'motion.dart';
import 'panel_header.dart';
import 'panel_title.dart';
import 'rule.dart';
import 'text_styles.dart';
import 'tokens.dart';
import 'window_caption.dart';

/// Whether a screen opens as a [FloatingWindow] in this window (an iPad, a Mac, the unfolded
/// Duo): a regular window with room for one at least [FloatingWindow.minWidth] wide, so the
/// screen inside keeps its regular layout. Otherwise it is pushed (`screenRoute`).
bool fitsFloatingWindow(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  final margin = context.tokens.padding * 2;
  return !Breakpoints.isCompact(size.width) &&
      size.width - margin >= FloatingWindow.minWidth &&
      size.height - margin >= FloatingWindow.minHeight;
}

/// Shows the screen [builder] makes as a window inside the app's (Settings on a big screen): a
/// [FloatingWindow] on forui's dialog route, the app behind it dimmed by the theme's barrier
/// colour. A click outside, its × or the screen's Escape closes it. [name] names the route (to find
/// it on the navigator). [around] puts something around the whole window (a panel's [PanelScope],
/// which its title bar shows).
Future<T?> showFloatingWindow<T>({
  required BuildContext context,
  required String title,
  required WidgetBuilder builder,
  String? name,
  Size size = FloatingWindow.defaultSize,
  bool hug = false,
  bool ownTitleBar = false,
  Widget Function(Widget window)? around,
}) => showDimmedDialog<T>(
  context: context,
  routeSettings: RouteSettings(name: name),
  barrierLabel: 'Close $title',
  builder: (context, animation) {
    final window = FloatingWindow(
      title: title,
      size: size,
      hug: hug,
      ownTitleBar: ownTitleBar,
      animation: animation,
      child: Builder(builder: builder),
    );
    return around == null ? window : around(window);
  },
);

/// A window drawn inside the app: a card with large corners, a line round it and a large shadow
/// ([DuoTokens.windowShadow]); a title bar as tall as the tab row (its title in the middle, × at
/// the end), a line, then [child]. It stays put, in the middle of the screen, not of its safe area;
/// only an on-screen keyboard takes room from it. As large as [size] where it fits with the app
/// showing around it; with [hug], only as tall as [child] (a panel: `openPanel`), its height
/// following it. With [ownTitleBar], [child] draws the bar itself (Settings' bar, split over its
/// sidebar and its page: [WindowTitleBar]s). [child] gets no insets ([MediaQuery]) and lays out by
/// its own width (a `LayoutBuilder`), not the screen's. It grows in with [animation] (its route's).
class FloatingWindow extends StatelessWidget {
  const FloatingWindow({
    super.key,
    required this.title,
    required this.child,
    this.size = defaultSize,
    this.hug = false,
    this.ownTitleBar = false,
    this.animation,
  });

  /// Settings' sidebar and a page at its readable width (scaled: 1.25 on iOS).
  static const defaultSize = Size(960, 680);

  /// The narrowest it gets: past [Breakpoints.regular], so a screen inside keeps
  /// its regular layout (Settings' sidebar).
  static const minWidth = 720.0;

  /// The least height it opens in.
  static const minHeight = 480.0;

  /// At most this much of the room, so the app shows around it.
  static const widthFraction = 0.85;
  static const heightFraction = 0.9;

  final String title;
  final Size size;
  final bool hug;
  final bool ownTitleBar;
  final Animation<double>? animation;
  final Widget child;

  /// Whether [context] is inside a floating window (a screen there drops its own app bar).
  static bool contains(BuildContext context) => context.getInheritedWidgetOfExactType<_InWindow>() != null;

  /// How tall its title bar is: the tab row's height.
  static double titleBarHeight(BuildContext context) => WindowCaption.bandOf(context).height;

  static final _curve = CurveTween(curve: Motion.ease);

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = context.theme;
    final media = MediaQuery.of(context);
    // The whole screen, its safe area too; the keyboard's top is the bottom when it's up.
    final insets = EdgeInsets.all(tokens.padding) + EdgeInsets.only(bottom: media.viewInsets.bottom);
    final area = insets.deflateRect(Offset.zero & media.size);
    // A window asking for less than the least (a panel) gets what it asks for.
    double fit(double wanted, double room, double fraction, double least) => math.min(
      room,
      math.max(math.min(least, wanted * tokens.scaling), math.min(wanted * tokens.scaling, room * fraction)),
    );
    final size = Size(
      fit(this.size.width, area.width, FloatingWindow.widthFraction, FloatingWindow.minWidth),
      fit(this.size.height, area.height, FloatingWindow.heightFraction, FloatingWindow.minHeight),
    );
    final rect = Rect.fromCenter(center: area.center, width: size.width, height: size.height);
    // No insets inside; the size stays the app's: forui's popovers check it against their
    // place on the screen (a window's size there flips a menu that fits).
    final inside = media.copyWith(
      padding: EdgeInsets.zero,
      viewPadding: EdgeInsets.zero,
      viewInsets: EdgeInsets.zero,
    );
    final radius = theme.style.borderRadius.xl;
    Widget window = Container(
      key: const Key('floating-window'),
      clipBehavior: Clip.antiAlias,
      // Raised, as menus and dialogs.
      decoration: BoxDecoration(
        color: context.tokens.ui.popover,
        borderRadius: radius,
        boxShadow: tokens.windowShadow,
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: theme.colors.border, width: theme.style.borderWidth),
      ),
      child: Column(
        mainAxisSize: hug ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!ownTitleBar) ...[_TitleBar(title: title), const Rule()],
          Flexible(
            fit: hug ? FlexFit.loose : FlexFit.tight,
            child: MediaQuery(
              data: inside,
              child: _InWindow(child: child),
            ),
          ),
        ],
      ),
    );
    if (animation case final animation?) {
      window = FadeTransition(
        opacity: animation.drive(_curve),
        child: ScaleTransition(
          scale: animation.drive(Tween(begin: Motion.appearFrom, end: 1.0).chain(_curve)),
          child: window,
        ),
      );
    }
    window = Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: title,
      child: window,
    );
    if (!hug) {
      return Stack(
        children: [Positioned.fromRect(rect: rect, child: window)],
      );
    }
    // As tall as its content, at most [size]'s height, in the middle of the same room.
    return Stack(
      children: [
        Positioned.fromRect(
          rect: Rect.fromCenter(center: area.center, width: size.width, height: area.height),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints.tightFor(width: size.width).copyWith(maxHeight: size.height),
              child: window,
            ),
          ),
        ),
      ],
    );
  }
}

class _InWindow extends InheritedWidget {
  const _InWindow({required super.child});

  @override
  bool updateShouldNotify(_InWindow oldWidget) => false;
}

/// The window's title in the middle and × at the end. A panel's ([PanelScope]) shows the title of
/// the page in front, its way back at the start.
class _TitleBar extends StatelessWidget {
  const _TitleBar({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    const key = Key('floating-window-title');
    final headings = PanelScope.maybeOf(context);
    if (headings == null) return WindowTitleBar(key: key, title: title);
    return ListenableBuilder(
      listenable: headings,
      builder: (context, _) {
        final heading = headings.current;
        if (heading.cancel != null || heading.done != null) {
          final gap = context.tokens.gap;
          return Container(
            key: key,
            height: math.max(44, FloatingWindow.titleBarHeight(context)),
            padding: EdgeInsets.symmetric(horizontal: gap / 2),
            child: PanelFormBar(
              title: Semantics(
                header: true,
                child: PanelHeaderText(heading.title, style: context.text.sm.semiBold),
              ),
              cancel: heading.cancel,
              done: heading.done,
              close: ChromeButton(
                key: const Key('floating-window-close'),
                icon: FLucideIcons.x,
                semanticsLabel: 'Close',
                onPress: () => unawaited(Navigator.of(context).maybePop()),
              ),
            ),
          );
        }
        return WindowTitleBar(key: key, title: heading.title, back: heading.back, header: true);
      },
    );
  }
}

/// A window's title bar, or a part of one ([FloatingWindow.ownTitleBar]): [title] in its
/// middle, a ‹ at its start when it has a way [back] ([backKey]), × at its end with [close]
/// (closing the window's route). [header]: the title is a heading for a screen reader (what
/// the window's own label doesn't say).
class WindowTitleBar extends StatelessWidget {
  const WindowTitleBar({
    super.key,
    required this.title,
    this.back,
    this.backKey = const Key('panel-back'),
    this.close = true,
    this.header = false,
  });

  final String title;
  final VoidCallback? back;
  final Key backKey;
  final bool close;
  final bool header;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final height = FloatingWindow.titleBarHeight(context);
    Widget text = PanelHeaderText(title, style: context.text.sm.semiBold);
    text = header ? Semantics(header: true, child: text) : ExcludeSemantics(child: text);
    return SizedBox(
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: height + gap),
            child: text,
          ),
          if (back case final back?)
            PositionedDirectional(
              start: gap / 2,
              child: ChromeButton(
                key: backKey,
                icon: FLucideIcons.chevronLeft,
                semanticsLabel: 'Back',
                onPress: back,
              ),
            ),
          if (close)
            PositionedDirectional(
              end: gap / 2,
              child: ChromeButton(
                key: const Key('floating-window-close'),
                icon: FLucideIcons.x,
                semanticsLabel: 'Close',
                onPress: () => unawaited(Navigator.of(context).maybePop()),
              ),
            ),
        ],
      ),
    );
  }
}
