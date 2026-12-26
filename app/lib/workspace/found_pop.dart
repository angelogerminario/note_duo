import 'package:flutter/animation.dart';

/// The match find shows grows a little and goes back each time another one is shown ([play]), so the eye
/// goes to it. [value] is 0 at rest, 1 at its largest.
class FoundPop {
  FoundPop(TickerProvider vsync) : _way = AnimationController(vsync: vsync, duration: _time);

  static const _time = Duration(milliseconds: 420);
  final AnimationController _way;

  late final Animation<double> value = _way.drive(
    TweenSequence([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: 1.0).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 35,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: Curves.easeInOutCubic)),
        weight: 65,
      ),
    ]),
  );

  /// [still]: Reduce Motion.
  void play({required bool still}) {
    if (still) {
      _way.value = 1;
    } else {
      _way.forward(from: 0).ignore();
    }
  }

  void dispose() => _way.dispose();
}
