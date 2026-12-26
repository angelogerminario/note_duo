import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Swipes back from anywhere on [child], as iOS's pages do since iOS 26: a finger going right.
/// What [child] holds goes first: a row scrolling sideways, a slider, a selection's handle and a
/// zoomed picture keep their drags ([_BackSwipe] needs the longest way of all), and a drag up or
/// down scrolls. Only on iOS: Android has its own swipe from the edges.
class BackSwipeArea extends StatelessWidget {
  const BackSwipeArea({
    super.key,
    required this.takes,
    required this.onStart,
    required this.onUpdate,
    required this.onEnd,
    required this.child,
  });

  /// Asked as a finger comes down: whether this page has the swipe (else one around it may).
  final ValueGetter<bool> takes;
  final VoidCallback onStart;

  /// How far the finger moved, in points.
  final ValueChanged<double> onUpdate;

  /// The finger's speed as it let go, in points a second.
  final ValueChanged<double> onEnd;
  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.translucent,
    excludeFromSemantics: true,
    gestures: {
      if (defaultTargetPlatform == TargetPlatform.iOS)
        _BackSwipe: GestureRecognizerFactoryWithHandlers<_BackSwipe>(
          () => _BackSwipe(debugOwner: this),
          (drag) => drag
            ..takes = takes
            ..onStart = ((_) => onStart())
            ..onUpdate = ((d) => onUpdate(d.primaryDelta ?? d.delta.dx))
            ..onEnd = ((d) => onEnd(d.primaryVelocity ?? 0)),
        ),
    },
    child: child,
  );
}

/// A finger's drag to the right, claimed only past the pan slop: by then every drag inside the page
/// has claimed its own.
class _BackSwipe extends HorizontalDragGestureRecognizer {
  _BackSwipe({super.debugOwner}) : super(supportedDevices: const {PointerDeviceKind.touch}) {
    onlyAcceptDragOnThreshold = true;
  }

  ValueGetter<bool>? takes;

  @override
  bool isPointerAllowed(PointerEvent event) => (takes?.call() ?? false) && super.isPointerAllowed(event);

  @override
  bool hasSufficientGlobalDistanceToAccept(PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) =>
      globalDistanceMoved > computePanSlop(pointerDeviceKind, gestureSettings);
}
