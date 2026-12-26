import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'motion.dart';
import 'sheets.dart';

/// A look at something before it is opened: a sheet over the lower half of the screen. Pulled up,
/// or opened from inside, it grows to the whole screen, [onOpen] puts the thing itself under it
/// and the sheet is gone; pulled down or tapped beside, it goes. Its content doesn't scroll: a drag
/// up anywhere on it pulls it.
Future<void> showPullSheet({
  required BuildContext context,
  required Widget Function(BuildContext context, VoidCallback open) builder,
  required VoidCallback onOpen,
}) {
  final pull = _Pull();
  return showAppSheet<void>(
    context: context,
    tall: true,
    around: (sheet) => _PullUp(pull: pull, onOpen: onOpen, child: sheet),
    builder: (context) => SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: builder(context, () => pull.open()),
    ),
  );
}

/// The way for what is in the sheet to open it.
class _Pull {
  VoidCallback open = () {};
}

class _PullUp extends StatefulWidget {
  const _PullUp({required this.pull, required this.onOpen, required this.child});

  final _Pull pull;
  final VoidCallback onOpen;
  final Widget child;

  @override
  State<_PullUp> createState() => _PullUpState();
}

class _PullUpState extends State<_PullUp> with SingleTickerProviderStateMixin {
  /// How far it goes from half the screen (0) to all of it (1).
  late final _up = AnimationController(vsync: this);
  var _opening = false;

  /// Pulled this far, or thrown up this fast, it opens when let go.
  static const _far = 64.0, _fast = 700.0;

  @override
  void initState() {
    super.initState();
    widget.pull.open = () => unawaited(_open());
  }

  @override
  void dispose() {
    _up.dispose();
    super.dispose();
  }

  double get _whole => MediaQuery.sizeOf(context).height - MediaQuery.viewPaddingOf(context).top;
  double get _half => MediaQuery.sizeOf(context).height * 0.52;

  void _pulled(DragUpdateDetails d) {
    if (!_opening) _up.value -= d.primaryDelta! / (_whole - _half);
  }

  void _letGo(DragEndDetails d) {
    if (_opening) return;
    final speed = -d.primaryVelocity!;
    if (speed > _fast || (speed > -_fast && _up.value * (_whole - _half) > _far)) {
      unawaited(_open());
    } else {
      _up.animateTo(0, duration: context.motion(Motion.move), curve: Motion.ease);
    }
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    final route = ModalRoute.of(context), navigator = Navigator.of(context);
    await _up.animateTo(1, duration: context.motion(Motion.move), curve: Motion.ease);
    if (!mounted) return;
    widget.onOpen();
    // The thing itself is drawn under the sheet before it goes, at once.
    await WidgetsBinding.instance.endOfFrame;
    if (mounted && route != null && route.isActive) navigator.removeRoute(route);
  }

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    gestures: {
      _UpwardDrag: GestureRecognizerFactoryWithHandlers<_UpwardDrag>(
        () => _UpwardDrag(debugOwner: this),
        (drag) => drag
          ..onUpdate = _pulled
          ..onEnd = _letGo,
      ),
    },
    child: AnimatedBuilder(
      animation: _up,
      builder: (context, child) => SizedBox(height: _half + (_whole - _half) * _up.value, child: child),
      child: widget.child,
    ),
  );
}

/// A drag that is this one's only upwards: a drag down is the sheet's own, which closes it.
class _UpwardDrag extends VerticalDragGestureRecognizer {
  _UpwardDrag({super.debugOwner}) {
    onlyAcceptDragOnThreshold = true;
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) =>
      globalDistanceMoved < -computeHitSlop(pointerDeviceKind, gestureSettings);
}
