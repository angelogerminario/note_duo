import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// The Mac's scrolling: Flutter's own for macOS, with three things a trackpad needs put right (internal 1963).
class MacScrollPhysics extends BouncingScrollPhysics {
  const MacScrollPhysics({super.parent}) : super(decelerationRate: ScrollDecelerationRate.fast);

  /// The fastest a list still goes when it runs over its end.
  static const _overEnd = BouncingScrollSimulation.maxSpringTransferVelocity;

  @override
  MacScrollPhysics applyTo(ScrollPhysics? ancestor) => MacScrollPhysics(parent: buildParent(ancestor));

  /// Swipe after swipe, macOS already speeds up what the trackpad sends. Flutter's extra speed for that is
  /// made for a finger on glass, and came on top.
  @override
  double carriedMomentum(double existingVelocity) => 0;

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    if (position.outOfRange) {
      return super.createBallisticSimulation(position, velocity.clamp(-_overEnd, _overEnd));
    }
    if (velocity >= 0) return super.createBallisticSimulation(position, velocity);
    // Flutter slows a list that runs over its bottom, but not over its top: this one is worked out upside down.
    final mirrored = super.createBallisticSimulation(
      FixedScrollMetrics(
        minScrollExtent: -position.maxScrollExtent,
        maxScrollExtent: -position.minScrollExtent,
        pixels: -position.pixels,
        viewportDimension: position.viewportDimension,
        axisDirection: position.axisDirection,
        devicePixelRatio: position.devicePixelRatio,
      ),
      -velocity,
    );
    return mirrored == null ? null : _Mirrored(mirrored);
  }
}

/// [_of] the other way round.
class _Mirrored extends Simulation {
  _Mirrored(this._of) : super(tolerance: _of.tolerance);

  final Simulation _of;

  @override
  double x(double time) => -_of.x(time);

  @override
  double dx(double time) => -_of.dx(time);

  @override
  bool isDone(double time) => _of.isDone(time);
}

/// How fast the fingers left the trackpad: the way they went in the last [_window], over its time.
///
/// Flutter's own takes the speed between two events next to each other. When one comes late the next is right
/// behind it, a big step in almost no time, and the list flew off (internal 1963).
class MacVelocityTracker extends MacOSScrollViewFlingVelocityTracker {
  MacVelocityTracker(super.kind);

  /// Three events of a trackpad, which sends one about every 8 ms.
  static const _window = Duration(milliseconds: 24);

  final _samples = <({Duration time, Offset at})>[];

  @override
  void addPosition(Duration time, Offset position) {
    super.addPosition(time, position);
    _samples.add((time: time, at: position));
    // The first one far enough back stays, to measure from.
    while (_samples.length > 2 && time - _samples[1].time >= _window) {
      _samples.removeAt(0);
    }
  }

  @override
  VelocityEstimate getVelocityEstimate() {
    final flutters = super.getVelocityEstimate();
    if (flutters.pixelsPerSecond == Offset.zero) return flutters; // The fingers rested before they left.
    final way = _samples.last.at - _samples.first.at;
    final time = _samples.last.time - _samples.first.time;
    // Never over less than an event's time: a swipe of two events may be that short.
    final seconds = (time < _event ? _event : time).inMicroseconds / Duration.microsecondsPerSecond;
    return VelocityEstimate(
      pixelsPerSecond: way / seconds,
      confidence: flutters.confidence,
      duration: flutters.duration,
      offset: flutters.offset,
    );
  }

  static const _event = Duration(milliseconds: 8);
}
