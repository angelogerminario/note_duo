import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

/// What the ink input needs of the board's viewport: where a screen point is on the canvas,
/// and moving the view (fingers pan and pinch while a drawing tool is picked).
abstract interface class InkViewport implements Listenable {
  double get scale;
  Offset get offset;
  Offset toWorld(Offset screen);
  void gesture(Offset from, Offset to, double factor);

  /// Fingers that panned lift moving at [velocity] (points a second): the view may glide on.
  void release(Offset velocity);

  /// A finger is down: a glide stops. True when one was going (the touch only stopped it).
  bool hold();
}

/// The speed of a pan's fingers (their middle), for [InkViewport.release]. A finger added or
/// lifted starts over (the middle jumps); the speed just before counts when the last finger
/// lifts right after (two fingers rarely lift together).
final class PanVelocity {
  PanVelocity(this._newTracker);

  /// The platform's own way of telling a finger's speed, as its lists have it
  /// (`ScrollBehavior.velocityTrackerBuilder`).
  final VelocityTracker Function(PointerEvent event) _newTracker;
  VelocityTracker? _tracker;
  var _samples = 0, _fingers = 0;
  Offset _before = Offset.zero;
  Duration _changed = Duration.zero, _last = Duration.zero;

  /// A finger still for this long before it lifts had stopped.
  static const _still = Duration(milliseconds: 40);

  /// The fingers' middle [at] as [event] moved one of them, [fingers] of them.
  void add(PointerEvent event, Offset at, int fingers) {
    final time = event.timeStamp;
    if (fingers != _fingers) {
      _before = _speed();
      _changed = time;
      _tracker = _newTracker(event);
      _samples = 0;
      _fingers = fingers;
    }
    _tracker!.addPosition(time, at);
    _samples++;
    _last = time;
  }

  /// The speed as the last finger lifts at [time] (none when it had stopped); starts over.
  Offset end(Duration time) {
    final speed = time - _last > _still
        ? Offset.zero
        : _samples < 3 && time - _changed < const Duration(milliseconds: 100)
        ? _before
        : _speed();
    _tracker = null;
    _samples = _fingers = 0;
    _before = Offset.zero;
    return speed;
  }

  Offset _speed() => _tracker?.getVelocityEstimate()?.pixelsPerSecond ?? Offset.zero;
}
