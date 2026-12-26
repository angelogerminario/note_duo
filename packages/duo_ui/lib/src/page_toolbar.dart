import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'phone_bar.dart' show PhoneBar;
import 'tokens.dart' show Breakpoints;
import 'toolbar_named_button.dart';
import 'toolbar_parts.dart';
import 'top_band.dart';

/// Where a page's toolbar stands on a phone: at the bottom, or on the folded Duo up the camera's
/// edge, in the strip iOS keeps there under the status column. A wider window has none: its pages
/// place their bars themselves.
enum PhoneToolbarPlace {
  bottom,
  left,
  right;

  /// The place for this window; null in a wider one.
  static PhoneToolbarPlace? of(BuildContext context) {
    if (!Breakpoints.isCompact(MediaQuery.sizeOf(context).width)) return null;
    return switch (TopBand.cornerOf(context)) {
      CameraCorner.right => right,
      CameraCorner.left => left,
      CameraCorner.none => bottom,
    };
  }

  bool get upright => this != bottom;

  /// The bar's distance from the screen's bottom: clear of the home indicator, as low as iOS's
  /// floating bars (the bar of screens' line, `SidebarCorner`'s).
  static double lowInset(BuildContext context) => math.max(16, MediaQuery.paddingOf(context).bottom - dip);

  /// How far it goes down into the safe area.
  static const dip = 14.0;

  /// An upright bar's distance from the screen's side: in the middle of the strip there (the
  /// page runs under it: its padding's sides are dropped, the screen's are the strip), or 12 (the
  /// bar at the bottom: from both sides).
  double sideInset(BuildContext context) {
    if (this == bottom) return PhoneBar.margin;
    final strip = MediaQuery.viewPaddingOf(context);
    final side = this == left ? strip.left : strip.right;
    return side > ToolbarMetrics.height ? (side - ToolbarMetrics.height) / 2 : PhoneBar.margin;
  }
}

/// One of a [PageToolbar]'s actions.
typedef PageAction = ({String key, IconData icon, String label, VoidCallback? onPress});

/// A page's actions in a toolbar on a phone (Kanban's Add Lane): at the bottom a pill of buttons with
/// their names under their icons ([ToolbarNamedButton]); on the folded Duo a rail of their icons up the camera's edge, at
/// its foot. Fills its stack (taps elsewhere go through); nothing in a wider window, where the page
/// keeps its own buttons ([shows]).
class PageToolbar extends StatelessWidget {
  const PageToolbar({super.key, required this.actions});

  final List<PageAction> actions;

  /// Whether this window puts a page's actions in a [PageToolbar].
  static bool shows(BuildContext context) => PhoneToolbarPlace.of(context) != null;

  /// A button's least width at the bottom.
  static const _least = 84.0;

  /// The room a page keeps under its content for the bar at the bottom (none on a rail).
  static double roomOf(BuildContext context) => PhoneToolbarPlace.of(context) == PhoneToolbarPlace.bottom
      ? ToolbarNamedButton.height + 2 * ToolbarMetrics.inset + PhoneToolbarPlace.lowInset(context) + 16
      : 0;

  @override
  Widget build(BuildContext context) {
    final place = PhoneToolbarPlace.of(context);
    if (place == null || actions.isEmpty) return const SizedBox.shrink();
    final low = PhoneToolbarPlace.lowInset(context);
    final upright = place.upright;
    final buttons = Flex(
      direction: upright ? Axis.vertical : Axis.horizontal,
      mainAxisSize: MainAxisSize.min,
      spacing: upright ? 0 : ToolbarMetrics.inset,
      children: [
        for (final a in actions)
          if (upright)
            ToolbarButton(key: Key(a.key), icon: Icon(a.icon), label: a.label, onPress: a.onPress)
          else
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: _least),
                child: ToolbarNamedButton(
                  key: Key(a.key),
                  icon: Icon(a.icon),
                  name: a.label,
                  onPress: a.onPress,
                ),
              ),
            ),
      ],
    );
    final bar = ToolbarPill(
      key: const Key('page-toolbar'),
      axis: upright ? Axis.vertical : Axis.horizontal,
      child: buttons,
    );
    return Padding(
      padding: EdgeInsets.only(
        bottom: low,
        left: place == PhoneToolbarPlace.right ? 0 : place.sideInset(context),
        right: place == PhoneToolbarPlace.left ? 0 : place.sideInset(context),
      ),
      child: Align(
        alignment: switch (place) {
          PhoneToolbarPlace.bottom => Alignment.bottomCenter,
          PhoneToolbarPlace.left => Alignment.bottomLeft,
          PhoneToolbarPlace.right => Alignment.bottomRight,
        },
        child: bar,
      ),
    );
  }
}
