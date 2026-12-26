import 'package:flutter/widgets.dart' show BuildContext, ScrollPosition;
import 'package:forui/forui.dart';

import 'motion.dart';
import 'touch.dart';

// forui's own motion, set once for its every widget: the app's times and curve (internal DESIGN §7).

/// A press: at once (forui waits 100 ms before it shows one), a small dip.
const pressStyle = FTappableStyleDelta.delta(
  pressedEnterDuration: Duration.zero,
  // How long a quick tap stays lit, a wait before the motion.
  pressedExitDuration: Duration(milliseconds: 100),
  motion: FTappableMotionDelta.delta(
    bounceDownDuration: Motion.light,
    bounceUpDuration: Motion.light,
    bounceDownCurve: Motion.ease,
  ),
);

/// The pick sliding along a bar of tabs ([FTabs]' control takes it).
const tabsMotion = FTabMotion(duration: Motion.move, curve: Motion.ease);

const _grow = FImmutableTween<double>(begin: Motion.appearFrom, end: 1);

/// [data] with what comes over the page (menus, dialogs, pickers, tips, notices) in the app's
/// times, on a [touch] device or with a pointer.
FThemeData withMotion(FThemeData data, {required bool touch}) {
  final enter = touch ? Motion.appearTouch : Motion.appear;
  const leave = Motion.leave;
  const notice = Motion.sheet;
  final popover = FPopoverMotionDelta.delta(
    entranceDuration: enter,
    exitDuration: leave,
    expandCurve: Motion.ease,
    scaleTween: _grow,
  );
  return data.copyWith(
    dialogRouteStyle: .delta(
      motion: .delta(entranceDuration: enter, exitDuration: leave),
    ),
    dialogStyle: .delta(
      motion: .delta(expandCurve: Motion.ease, scaleTween: _grow),
    ),
    popoverStyle: .delta(motion: popover),
    popoverMenuStyle: .delta(motion: popover),
    selectStyle: .delta(contentStyle: .delta(motion: popover)),
    tooltipStyle: const .delta(
      motion: .delta(
        entranceDuration: Motion.appear,
        exitDuration: Motion.light,
        scaleTween: FImmutableTween(begin: 1, end: 1),
      ),
    ),
    toasterStyle: .delta(
      motion: .delta(expandDuration: notice, collapseDuration: notice),
      toastStyles: .delta([
        .all(
          .delta(
            motion: .delta(
              entranceDuration: notice,
              dismissDuration: notice,
              transitionDuration: notice,
              reentranceDuration: notice,
              exitDuration: notice,
            ),
          ),
        ),
      ]),
    ),
  );
}

extension ScrollGlide on ScrollPosition {
  /// To [to] over [over]; at once when that is nothing.
  Future<void> glideTo(double to, Duration over) async {
    if (over == Duration.zero) return jumpTo(to);
    await animateTo(to, duration: over, curve: Motion.ease);
  }
}

extension AppearContext on BuildContext {
  /// How long a thing takes to appear here: [Motion.appear], longer on a touch screen, none with
  /// Reduce Motion.
  Duration get appear => motion(isTouch ? Motion.appearTouch : Motion.appear);

  /// How long a page, a strip or a list takes to go by itself to another place: it shows which way
  /// it went. None with Reduce Motion ([ScrollGlide.glideTo] jumps then).
  Duration get glide => motion(Motion.sheet);
}
