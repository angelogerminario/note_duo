import 'package:flutter/gestures.dart';

/// Two fingers pan and pinch; one finger is left to what is around (the note scrolls).
///
/// It joins the gesture arena for every touch but claims it only once a second finger is down
/// while the first is still undecided: a finger that already scrolls the note keeps it. A lone
/// finger lifted is given up, so taps and double taps still work.
class TwoFingerRecognizer extends OneSequenceGestureRecognizer {
  TwoFingerRecognizer({super.debugOwner}) : super(supportedDevices: {PointerDeviceKind.touch});

  /// The fingers' middle moved `from` → `to` (local points) and their spread changed by `factor`.
  void Function(Offset from, Offset to, double factor)? onUpdate;

  final _points = <int, Offset>{};
  bool _accepted = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _points[event.pointer] = event.localPosition;
    if (_points.length >= 2 && !_accepted) resolve(GestureDisposition.accepted);
  }

  @override
  void acceptGesture(int pointer) => _accepted = true;

  @override
  void rejectGesture(int pointer) {
    _points.remove(pointer);
    stopTrackingPointer(pointer);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      if (!_points.containsKey(event.pointer)) return;
      if (!_accepted || _points.length < 2) {
        _points[event.pointer] = event.localPosition;
        return;
      }
      final before = _middle(), spreadBefore = _spread(before);
      _points[event.pointer] = event.localPosition;
      final after = _middle(), spreadAfter = _spread(after);
      onUpdate?.call(before, after, spreadBefore > 0 ? spreadAfter / spreadBefore : 1);
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _points.remove(event.pointer);
      if (!_accepted) resolvePointer(event.pointer, GestureDisposition.rejected);
      stopTrackingPointer(event.pointer);
    }
  }

  Offset _middle() => _points.values.reduce((a, b) => a + b) / _points.length.toDouble();

  double _spread(Offset middle) =>
      _points.values.map((p) => (p - middle).distance).reduce((a, b) => a + b) / _points.length;

  @override
  void didStopTrackingLastPointer(int pointer) {
    _accepted = false;
    _points.clear();
  }

  @override
  String get debugDescription => 'two fingers';
}
