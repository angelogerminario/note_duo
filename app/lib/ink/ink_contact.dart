import 'package:flutter/gestures.dart';

/// What the ink input made of a contact on the glass (`InkInput`'s palm rules).
enum InkRole {
  /// Draws (or erases).
  stroke,

  /// A finger that hasn't passed the pan gates yet: does nothing.
  pending,

  /// Moves the board.
  pan,

  /// A resting hand: ignored until it lifts.
  palm,
}

/// One contact while a drawing tool is picked.
class InkContact {
  InkContact({
    required this.pointer,
    required this.kind,
    required this.start,
    required this.downTime,
    required this.radius,
  }) : at = start;

  final int pointer;
  final PointerDeviceKind kind;
  final Offset start;

  /// Microseconds, the touch clock.
  final int downTime;
  Offset at;

  /// The widest seen, in points (UITouch.majorRadius).
  double radius;

  /// The farthest from [start] it has been.
  double travel = 0;
  InkRole role = InkRole.pending;

  bool get isTouch => kind == PointerDeviceKind.touch;
  bool get isStylus => kind == PointerDeviceKind.stylus || kind == PointerDeviceKind.invertedStylus;

  void moveTo(Offset p, double radius) {
    at = p;
    if (radius > this.radius) this.radius = radius;
    final d = (p - start).distance;
    if (d > travel) travel = d;
  }
}
