import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:kalender/kalender.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import 'week_link.dart';

/// Week's columns moved freely: kalender's free-scrolling days page a day a swipe, so its own drag is
/// off and this one moves them: a swipe glides on at the finger's speed, slowing as the platform's
/// lists do, and rests on a day's edge. The picked day stays; [link] hears where the columns are. A day
/// [reveal]ed too far away goes to [far] (Week begins anew at its week).
class WeekScroller implements WeekDriver {
  WeekScroller(this.link, {required this.far, required this.glide, required this.fling});

  final WeekLink link;
  final ValueChanged<DateTime> far;

  /// How long the columns take to go to a day by themselves.
  final Duration Function() glide;

  /// How the columns let go at a speed glide on (the platform's scrolling), from 0; null: they don't.
  final Simulation? Function(double speed) fling;

  MultiDayViewController? _view;

  /// The day of kalender's page 0 (a page is a day).
  DateTime _page0 = WeekLink.epoch;

  /// Where the columns are going (null at rest or under a finger).
  double? _goal;
  Timer? _rest;

  static const _days = 7;

  /// [controller]'s columns, the first one on [first].
  void attach(KalenderController controller, DateTime first) {
    detach();
    final view = controller.viewController as MultiDayViewController;
    _view = view;
    _page0 = addDays(first, -view.initialPage);
    view.pageController.addListener(_moved);
    link.driver = this;
    _soon(() {
      if (identical(_view, view)) _publishNow(first);
    });
  }

  void detach() {
    _view?.pageController.removeListener(_moved);
    _view = null;
    _goal = null;
    _rest?.cancel();
    if (!identical(link.driver, this)) return;
    link.driver = null;
    _soon(() {
      if (link.driver != null) return;
      link
        ..first.value = null
        ..firstDay.value = null;
    });
  }

  /// [change] now, or once the frame is built when told while it is (what hears [link]
  /// rebuilds; a Week begins and ends while its frame is built), unless [link] is gone by then.
  void _soon(VoidCallback change) {
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!link.disposed) change();
      });
    } else if (!link.disposed) {
      change();
    }
  }

  ScrollPosition? get _position {
    final pages = _view?.pageController;
    if (pages == null || !pages.hasClients) return null;
    final p = pages.position;
    return p.hasViewportDimension && p.viewportDimension > 0 && p.hasPixels && p.hasContentDimensions
        ? p
        : null;
  }

  double _column(ScrollPosition p) => p.viewportDimension / _days;

  double _clamped(ScrollPosition p, double pixels) => pixels.clamp(p.minScrollExtent, p.maxScrollExtent);

  void _moved() {
    final view = _view;
    _soon(() {
      if (identical(view, _view)) _publishNow(null);
    });
  }

  /// Where the columns are, or [initial] (the first one's day) before they are laid out.
  void _publishNow(DateTime? initial) {
    if (_position case final p?) {
      _publish(daysBetween(WeekLink.epoch, _page0) + p.pixels / _column(p));
    } else if (initial != null) {
      _publish(daysBetween(WeekLink.epoch, initial).toDouble());
    }
  }

  void _publish(double first) {
    link.first.value = first;
    link.firstDay.value = addDays(WeekLink.epoch, first.round());
  }

  void _go(ScrollPosition p, double target, Duration duration, Curve curve) {
    if (duration == Duration.zero) {
      _goal = null;
      return p.jumpTo(target);
    }
    _goal = target;
    p.animateTo(target, duration: duration, curve: curve).whenComplete(() {
      if (_goal == target) _goal = null;
    });
  }

  @override
  void dragStart() {
    _rest?.cancel();
    _goal = null;
    // Held where it is: a glide stops under the finger.
    if (_position case final p?) p.jumpTo(p.pixels);
  }

  @override
  void dragUpdate(double dx) {
    if (_position case final p?) p.jumpTo(_clamped(p, p.pixels - dx));
  }

  @override
  void dragEnd(double velocity) {
    final p = _position;
    if (p == null) return;
    final col = _column(p), v = -velocity;
    // Where the glide comes to rest (any is over in a minute), on a day's edge.
    final way = fling(v)?.x(60);
    final rest = p.pixels + (way ?? 0);
    final target = _clamped(p, (rest / col).round() * col);
    final left = target - p.pixels;
    if (left.abs() < 0.5) return;
    if (way != null && left.sign == v.sign) {
      // Easing out from the finger's speed: decelerate starts at twice the mean speed.
      final ms = (2000 * left.abs() / v.abs()).clamp(220.0, 1400.0);
      _go(p, target, Duration(milliseconds: ms.round()), Curves.decelerate);
    } else {
      _go(p, target, Motion.move, Motion.ease);
    }
  }

  @override
  void wheel(double dx) {
    final p = _position;
    if (p == null) return;
    _goal = null;
    p.jumpTo(_clamped(p, p.pixels + dx));
    // Once the wheel stops: onto a day's edge.
    _rest?.cancel();
    _rest = Timer(const Duration(milliseconds: 140), () => dragEnd(0));
  }

  @override
  void by(int days) {
    final p = _position;
    if (p == null) return;
    final col = _column(p), from = _goal ?? p.pixels;
    _go(p, _clamped(p, ((from / col).round() + days) * col), glide(), Motion.ease);
  }

  @override
  void reveal(DateTime day) {
    final p = _position;
    if (p == null) return;
    final col = _column(p);
    // Among the columns where they come to rest: nothing moves.
    final first = addDays(_page0, ((_goal ?? p.pixels) / col).round());
    if (!day.isBefore(first) && day.isBefore(addDays(first, _days))) return;
    final monday = mondayOf(day), target = daysBetween(_page0, monday) * col;
    if ((target - p.pixels).abs() > 21 * col) return far(monday);
    _go(p, _clamped(p, target), glide(), Motion.ease);
  }
}

/// [child] moving Week's columns ([WeekLink.driver]): a horizontal drag (a finger, a pen or a
/// trackpad; a mouse's drag makes an event), a sideways wheel. Not [enabled], it lets them be
/// (in the tree all the same: what is under it keeps its state).
class WeekDrag extends StatelessWidget {
  const WeekDrag({super.key, required this.link, this.enabled = true, required this.child});

  final WeekLink link;
  final bool enabled;
  final Widget child;

  static const _devices = {
    PointerDeviceKind.touch,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.unknown,
  };

  /// The trackpad touched: a glide ends on the day it is at.
  void _stop() => link.driver
    ?..dragStart()
    ..dragEnd(0);

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: (e) {
      if (enabled && e is PointerScrollInertiaCancelEvent) _stop();
      if (enabled && e is PointerScrollEvent && e.scrollDelta.dx.abs() > e.scrollDelta.dy.abs()) {
        GestureBinding.instance.pointerSignalResolver.register(
          e,
          (e) => link.driver?.wheel((e as PointerScrollEvent).scrollDelta.dx),
        );
      }
    },
    child: GestureDetector(
      supportedDevices: _devices,
      // A finger put down stops a glide, as in a list; not moving them, they rest on the nearest day.
      onHorizontalDragDown: enabled ? (_) => link.driver?.dragStart() : null,
      onHorizontalDragStart: enabled ? (_) => link.driver?.dragStart() : null,
      onHorizontalDragUpdate: enabled ? (d) => link.driver?.dragUpdate(d.delta.dx) : null,
      onHorizontalDragEnd: enabled ? (d) => link.driver?.dragEnd(d.primaryVelocity ?? 0) : null,
      onHorizontalDragCancel: enabled ? () => link.driver?.dragEnd(0) : null,
      child: child,
    ),
  );
}
