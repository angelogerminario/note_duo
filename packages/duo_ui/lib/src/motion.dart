import 'package:flutter/animation.dart' show Cubic, Curve, FlippedCurve;
import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation;
import 'package:flutter/widgets.dart' show BuildContext, MediaQuery;

/// The app's timings (internal DESIGN §7): how long a thing takes to move, by what it is, so the
/// same kind of motion takes the same time everywhere. Delays, waits and repeats (a long press, a
/// save's pause, a caret's blink) are not motion and keep their own times.
abstract final class Motion {
  /// A hover, a press, a pick lighting up, new words: only paint, over what is already so.
  static const light = Duration(milliseconds: 160);

  /// The caret going to its next place: over before the next key.
  static const caret = Duration(milliseconds: 100);

  /// A dialog, a window or a tip coming in with a pointer (`context.appear`).
  static const appear = Duration(milliseconds: 200);

  /// The same on a touch screen.
  static const appearTouch = Duration(milliseconds: 260);

  /// What appeared, going.
  static const leave = Duration(milliseconds: 160);

  /// How big what appears starts.
  static const appearFrom = 0.96;

  /// A thing let go, going to its place.
  static const move = Duration(milliseconds: 280);

  /// A chevron turning in the sidebar.
  static const chevron = Duration(milliseconds: 280);

  /// Another screen (Notes, To-do, Calendar), the look changing.
  static const screen = Duration(milliseconds: 360);

  /// A side column, a sheet, the drawer, a phone's bars, a calendar's page.
  static const sheet = Duration(milliseconds: 380);

  /// What nothing waits for: a scrollbar's fade, a loading line, the calendar's sidebar sections
  /// folding.
  static const slow = Duration(milliseconds: 420);

  /// A phone's page opened or gone back from (`PagePush`), as long as iOS's own push.
  static const page = Duration(milliseconds: 500);

  /// A pressed button of a toolbar or the bar of screens coming back up, on [bounceUp].
  static const bounce = Duration(milliseconds: 380);

  /// The bar of screens: its selection, its buttons, the bar itself, on [slideSpring].
  static const slide = Duration(milliseconds: 460);

  /// The morph of the editing toolbars, menus and panels, on [spring].
  static const toolbar = Duration(milliseconds: 420);

  /// The files list and the sidebar's sections, on [spring].
  static const tree = Duration(milliseconds: 420);

  /// Motion's curve: a quick start, a soft end, no overshoot.
  static const ease = Cubic(0.25, 0.8, 0.25, 1);

  /// The morph's and the files list's spring: a little overshoot.
  static const spring = SpringCurve();

  /// The bar of screens' spring, over [slide].
  static const slideSpring = SpringCurve(seconds: 0.46);

  /// The bounce of a toolbar's button.
  static const bounceUp = FlippedCurve(SpringCurve(seconds: 0.38, stiffness: 320, damping: 0.55));
}

extension MotionContext on BuildContext {
  /// Whether Reduce Motion is on (the device's setting): motion goes at once.
  bool get reduceMotion => MediaQuery.maybeDisableAnimationsOf(this) ?? false;

  /// [duration], or none with Reduce Motion.
  Duration motion(Duration duration) => reduceMotion ? Duration.zero : duration;
}

/// A spring as a curve (iOS's springs: a quick start, a slight overshoot, settled by the end):
/// the spring's position after [seconds] × t, for an animation that lasts [seconds].
class SpringCurve extends Curve {
  const SpringCurve({this.seconds = 0.42, this.stiffness = 260, this.damping = 0.74});

  final double seconds;
  final double stiffness;

  /// The damping ratio: 1 never overshoots, lower overshoots more.
  final double damping;

  /// Each curve's spring, made once (a curve is read every frame by every piece moving).
  static final _springs = Expando<SpringSimulation>();

  @override
  double transformInternal(double t) {
    final spring = _springs[this] ??= SpringSimulation(
      SpringDescription.withDampingRatio(mass: 1, stiffness: stiffness, ratio: damping),
      0,
      1,
      0,
    );
    return spring.x(t * seconds);
  }
}
