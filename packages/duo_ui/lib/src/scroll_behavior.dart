import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart' show GestureVelocityTrackerBuilder;
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart' show FBuildContext;

import 'mac_scrolling.dart';
import 'motion.dart';
import 'tokens.dart';

/// How the app's lists scroll: as each platform's own, which Flutter picks (internal 1759), the
/// Mac's with a few repairs ([MacScrollPhysics]). Ours are only the looks: on a desktop a vertical list shows a thin round scrollbar in the border colour
/// while it scrolls, 7 × the size scale wide; on Android a list stretches at its ends.
class AppScrollBehavior extends ScrollBehavior {
  const AppScrollBehavior();

  static const _desktops = {TargetPlatform.macOS, TargetPlatform.linux, TargetPlatform.windows};

  /// How something that isn't a list (a board, Week's columns) glides on when let go at [speed]
  /// (points a second, along its way), from 0: the platform's own scrolling, as the lists around
  /// [context] have it. Null: too slow to glide.
  static Simulation? glide(BuildContext context, double speed) {
    final physics = ScrollConfiguration.of(context).getScrollPhysics(context);
    if (speed.abs() < physics.minFlingVelocity) return null;
    return physics.createBallisticSimulation(
      FixedScrollMetrics(
        minScrollExtent: double.negativeInfinity,
        maxScrollExtent: double.infinity,
        pixels: 0,
        viewportDimension: 0,
        axisDirection: AxisDirection.down,
        devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      ),
      speed.clamp(-physics.maxFlingVelocity, physics.maxFlingVelocity),
    );
  }

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => getPlatform(context) == TargetPlatform.macOS
      ? const MacScrollPhysics(parent: RangeMaintainingScrollPhysics())
      : super.getScrollPhysics(context);

  @override
  GestureVelocityTrackerBuilder velocityTrackerBuilder(BuildContext context) =>
      getPlatform(context) == TargetPlatform.macOS
      ? (event) => MacVelocityTracker(event.kind)
      : super.velocityTrackerBuilder(context);

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) =>
      getPlatform(context) == TargetPlatform.android
      ? StretchingOverscrollIndicator(axisDirection: details.direction, child: child)
      : child;

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    if (axisDirectionToAxis(details.direction) == Axis.horizontal) return child;
    if (!isDesktop) return child;
    return scrollbar(context, details.controller, child);
  }

  /// Whether the app runs on a computer (macOS, Windows, Linux).
  static bool get isDesktop => _desktops.contains(defaultTargetPlatform);

  /// The app's thin round scrollbar over [child], [controller]'s list; [always]: shown while
  /// there is more to scroll to, not only while it scrolls (a wide table's, which a mouse moves
  /// only by it), inside its own box rather than the screen's padding.
  static Widget scrollbar(
    BuildContext context,
    ScrollController? controller,
    Widget child, {
    bool always = false,
  }) {
    final tokens = context.tokens;
    return RawScrollbar(
      controller: controller,
      thumbVisibility: always,
      thumbColor: context.theme.colors.border,
      thickness: 7 * tokens.scaling,
      radius: context.theme.style.borderRadius.pill.topLeft,
      minThumbLength: 48,
      padding: (always ? EdgeInsets.zero : MediaQuery.paddingOf(context)) + EdgeInsets.all(tokens.gap / 8),
      fadeDuration: Motion.slow,
      timeToFade: const Duration(milliseconds: 600),
      child: child,
    );
  }
}
