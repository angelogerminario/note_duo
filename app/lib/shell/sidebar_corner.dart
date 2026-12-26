import 'dart:math' as math;

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// The strip iOS keeps beside the content on the Duo's folded screen (for its own tab bar
/// there): its side and width.
typedef ScreenStrip = ({bool right, double width});

/// The strip in [media] on iOS: a safe area on one side only, which no other iPhone has (on
/// its side an iPhone's is on both; internal 444).
ScreenStrip? screenStripOf(MediaQueryData media, {TargetPlatform? platform}) {
  if ((platform ?? defaultTargetPlatform) != TargetPlatform.iOS) return null;
  final pad = media.viewPadding;
  if ((pad.left > 0) == (pad.right > 0)) return null;
  return pad.right > 0 ? (right: true, width: pad.right) : (right: false, width: pad.left);
}

/// Where the screens' bar sits: its left edge and its bottom (both from the screen's, the
/// sidebar's left edge in a sidebar) and its items' width ([FloatingNavBar.sized]).
typedef BarSpot = ({double left, double bottom, double itemWidth});

/// The sidebar's bottom corner on this screen ([SidebarCorner], the screens' bar): where the
/// button and the bar go, read from the screen's safe area ([media]) and the app's sizes.
class CornerPlaces {
  CornerPlaces._(this.media, this.tokens, this.bar, {required this.compact, required this.size})
    : strip = compact ? screenStripOf(media) : null,
      margin = compact ? tokens.padding : tokens.gap * 1.5;

  /// The places in [context] (outside the sidebar's safe area: it reads the screen's); without
  /// a [button] the bar alone (since internal 1015 Settings is a row of the sidebar).
  factory CornerPlaces.of(
    BuildContext context, {
    required bool compact,
    FloatingNavBar? bar,
    bool button = false,
  }) => CornerPlaces._(
    MediaQuery.of(context),
    context.tokens,
    bar,
    compact: compact,
    size: button ? RoundButton.sizeOf(context, SidebarCorner.diameter) : 0,
  );

  final MediaQueryData media;
  final DuoTokens tokens;
  final FloatingNavBar? bar;
  final bool compact;

  /// The button's diameter (0: no button).
  final double size;

  /// Whether a button takes room beside the bar (not in the Duo's strip, where it is aside).
  bool get _buttonBeside => size > 0 && strip == null;
  final ScreenStrip? strip;

  /// How far the button and the bar keep from the screen's or the column's edges.
  final double margin;

  double get _barHeight => bar?.size.height ?? 0;

  /// Clear of the home indicator, as low as iOS's floating bars: the taller of the button and
  /// the bar sits there, the other centred on the same line (the button alone in the strip).
  double get _low => math.max(margin, media.viewPadding.bottom - 14);
  double get _line => _low + math.max(_buttonBeside ? size : 0, _barHeight) / 2;

  /// The button's bottom and its distance from the sidebar's end.
  double get buttonBottom => strip != null ? SidebarCorner.stripBottom : _line - size / 2;
  double get buttonEnd => switch (strip) {
    final strip? => math.max(0, (strip.width - size) / 2),
    null => margin + (compact ? media.padding.right : 0),
  };

  /// The bar's bottom, at a sidebar's or floating at the screen's.
  double get barBottom => _line - _barHeight / 2;

  /// How much of the sidebar's bottom the button and the bar cover, from the screen's bottom.
  double get room =>
      math.max(_buttonBeside ? buttonBottom + size : 0.0, bar == null ? 0.0 : barBottom + _barHeight);

  /// The bar at the bottom of a sidebar [width] wide, level with the button: centred where that
  /// keeps it clear of the button (a phone's sidebar, the Duo's with the button in the strip),
  /// else centred in the room beside it, its items narrower where even that is too little (a
  /// narrow column).
  BarSpot barIn(double width) {
    final bar = this.bar!;
    final clear = _buttonBeside ? width - buttonEnd - size - tokens.gap : width - margin;
    final barWidth = bar.size.width, itemWidth = bar.item.width;
    final centred = (width - barWidth) / 2;
    final double left, items;
    if (centred + barWidth <= clear) {
      (left, items) = (centred, itemWidth);
    } else if (barWidth <= clear - margin) {
      (left, items) = (margin + (clear - margin - barWidth) / 2, itemWidth);
    } else {
      (left, items) = (margin, bar.itemWidthFor(clear - margin));
    }
    return (left: left, bottom: barBottom, itemWidth: items);
  }

  /// The bar floating at the screen's bottom left, on the line it has in the sidebar.
  BarSpot get floating => (left: margin + media.padding.left, bottom: barBottom, itemWidth: bar!.item.width);

  /// How much of the page's bottom the floating bar covers, a gap over it.
  double get floatingRoom => bar == null ? 0 : barBottom + _barHeight + tokens.gap;
}

/// The sidebar with [button] floating in its bottom corner (Settings until internal 1015;
/// none now): on a phone at the bottom right of the screen; on the Duo
/// folded in the strip iOS keeps on the screen's side, in its middle, as low as iOS's own controls
/// there (the strip the page's text runs into too: `PageFrame`); in a regular window ([compact]
/// false) at the bottom right of the sidebar's column. Put it outside the sidebar's safe area: it
/// reads the screen's. The sidebar's list keeps room at its end ([roomOf]) for the button and for
/// [bar] (the screens' bar), which floats over the shell (`ScreenBarLayer`) at the place
/// [CornerPlaces.barIn] gives it.
class SidebarCorner extends StatelessWidget {
  const SidebarCorner({super.key, required this.compact, this.button, this.bar, required this.child});

  final bool compact;
  final Widget? button;
  final FloatingNavBar? bar;
  final Widget child;

  /// The button's diameter (50 on an iPhone, 40 on the Mac).
  static const diameter = 40.0;

  /// How far above the screen's bottom iOS 27.1 ends its controls in the Duo's strip.
  static const stripBottom = 24.0;

  /// How much of the sidebar's bottom the button and the bar cover, from the screen's bottom
  /// edge: room to leave at the end of its list.
  static double roomOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_CornerRoom>()?.room ?? 0;

  @override
  Widget build(BuildContext context) {
    final places = CornerPlaces.of(context, compact: compact, bar: bar, button: button != null);
    final right = places.strip?.right ?? true;
    final room = places.room;
    return Stack(
      fit: StackFit.expand,
      children: [
        _CornerRoom(room: room > 0 ? room + context.tokens.gap : 0, child: child),
        if (button case final button?)
          Positioned(
            key: const Key('sidebar-corner'),
            right: right ? places.buttonEnd : null,
            left: right ? null : places.buttonEnd,
            bottom: places.buttonBottom,
            child: button,
          ),
      ],
    );
  }
}

class _CornerRoom extends InheritedWidget {
  const _CornerRoom({required this.room, required super.child});

  final double room;

  @override
  bool updateShouldNotify(_CornerRoom oldWidget) => room != oldWidget.room;
}
