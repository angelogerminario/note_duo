import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageRoute;
import 'package:flutter/widgets.dart';

import 'back_swipe.dart';
import 'motion.dart';
import 'page_push.dart';
import 'touch.dart';

/// A screen pushed over another (Settings, the design gallery, a page of Settings on a phone). On a
/// touch screen with iOS's push: it slides in from the right over the one behind, which slides a
/// third of the way left and dims, and a swipe takes it back: from the left edge, on iOS from
/// anywhere ([BackSwipeArea]). On a desktop it fades in.
Route<T> screenRoute<T>({required WidgetBuilder builder, String? name}) => _ScreenRoute<T>(
  builder: builder,
  settings: RouteSettings(name: name),
);

/// [screenRoute] as a [Page], for a navigator built from a list of pages.
Page<T> screenPage<T>({required LocalKey key, required Widget child, String? name}) =>
    _ScreenPage<T>(key: key, name: name, child: child);

class _ScreenPage<T> extends Page<T> {
  const _ScreenPage({super.key, super.name, required this.child});

  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) => _ScreenRoute<T>(builder: (_) => child, settings: this);
}

class _ScreenRoute<T> extends CupertinoPageRoute<T> {
  _ScreenRoute({required super.builder, super.settings});

  bool get _slides => navigator!.context.isTouch;

  @override
  Duration get transitionDuration =>
      _slides ? super.transitionDuration : navigator!.context.motion(Motion.appear);

  // With a pointer the page behind stays where it is.
  @override
  DelegatedTransitionBuilder? get delegatedTransition => _slides ? super.delegatedTransition : null;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => _slides
      ? super.buildTransitions(
          context,
          animation,
          secondaryAnimation,
          BackSwipeArea(
            // A page over another keeps the swipe while it can't go (one still coming in): it would
            // close the screen around both.
            takes: () => !isFirst,
            onStart: _swipeStart,
            onUpdate: _swipeUpdate,
            onEnd: _swipeEnd,
            child: child,
          ),
        )
      : FadeTransition(
          opacity: animation.drive(CurveTween(curve: Motion.ease)),
          child: child,
        );

  /// The navigator told of a swipe, until the page has settled.
  NavigatorState? _swiped;
  bool _held = false;

  void _swipeStart() {
    if (!popGestureEnabled) return;
    _held = true;
    _swiped = navigator!..didStartUserGesture();
  }

  double get _width => navigator?.context.size?.width ?? 1;

  void _swipeUpdate(double delta) {
    if (_held) controller!.value -= delta / _width;
  }

  /// Let go: as the swipe from the edge does (`CupertinoPageRoute`), its times and curve.
  void _swipeEnd(double velocity) {
    if (!_held) return;
    _held = false;
    final motion = controller!, speed = velocity / _width;
    final stays = !isCurrent ? isActive : (speed.abs() >= 1 ? speed <= 0 : motion.value > 0.5);
    if (stays) {
      motion.animateTo(1, duration: PagePush.settle, curve: PagePush.top);
    } else {
      if (isCurrent) navigator!.pop();
      if (motion.isAnimating) motion.animateBack(0, duration: PagePush.settle, curve: PagePush.top);
    }
    if (!motion.isAnimating) return _swipeOver();
    void settled(AnimationStatus status) {
      motion.removeStatusListener(settled);
      _swipeOver();
    }

    motion.addStatusListener(settled);
  }

  void _swipeOver() {
    _swiped?.didStopUserGesture();
    _swiped = null;
  }

  @override
  void dispose() {
    // Gone mid-swipe: the navigator takes touches again.
    if (_swiped case final navigator?) {
      _swiped = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (navigator.mounted) navigator.didStopUserGesture();
      });
    }
    super.dispose();
  }

  // The page's child now: the page may have been built anew since.
  @override
  Widget buildContent(BuildContext context) => switch (settings) {
    _ScreenPage<T>(:final child) => child,
    _ => super.buildContent(context),
  };
}
