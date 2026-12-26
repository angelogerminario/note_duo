import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// The side column's width and whether it is folded away. Folded it is 0 wide and keeps the
/// width it had open; open it is never wider than [limit] (the window's half: it may have
/// narrowed since). [show] slides it open or shut, from where it is. A drag holds it at the
/// finger's width ([dragTo]), under its least width too; let go ([letGo]) it runs on to its edge or
/// goes back to its least width.
class SideColumnController extends ChangeNotifier implements ValueListenable<double> {
  SideColumnController(this._size, {required TickerProvider vsync, bool collapsed = false})
    : _collapsed = collapsed,
      _slide = AnimationController(vsync: vsync, value: 1) {
    _slide
      ..addListener(notifyListeners)
      ..addStatusListener((status) {
        if (status.isCompleted) _rest();
      });
  }

  final AnimationController _slide;

  double _size;
  bool _collapsed;

  /// The width a drag holds it at; null with no drag on it.
  double? _held;

  /// Where a slide under way runs from and to.
  ({double from, double to})? _run;

  /// The width that counts as whole ([openness]) in the drag or the slide that last moved it, and
  /// whether it was a drag.
  double _whole = 0;
  var _dragged = false;

  double limit = double.infinity;

  /// Whether a slide under way goes back to its least width after a drag that didn't fold it away.
  var _returning = false;

  /// Whether it slides, by itself (not under a finger).
  bool get moving => _run != null;

  /// What it takes of the page, its rule too.
  double get beside => value > 0 ? value + 1 : 0;

  /// Whether it is open, not on its way in or out (a drag may hold it, or it goes back after one): its
  /// own top row has the page's button then.
  late final settled = ValueNotifier(!_collapsed);

  void _changed() {
    settled.value = !_collapsed && (!moving || _returning);
    notifyListeners();
  }

  /// Whether the grip shows itself engaged: something is on the line ([engage]).
  final grip = ValueNotifier(false);
  final _engaged = <Object>{};
  var _disposed = false;

  /// [who] is on the line (a pointer over an edge, a drag on it) or has left it.
  void engage(Object who, bool on) {
    on ? _engaged.add(who) : _engaged.remove(who);
    grip.value = _engaged.isNotEmpty;
  }

  /// An edge going away: what it held goes, the grip told after the frame (not while the
  /// tree is torn down).
  void release(Iterable<Object> who) {
    final removed = [for (final w in who) _engaged.remove(w)];
    if (!removed.contains(true)) return;
    scheduleMicrotask(() {
      if (!_disposed) grip.value = _engaged.isNotEmpty;
    });
  }

  bool get collapsed => _collapsed;

  /// Whether a drag has it now: held, or running on or back once let go.
  bool get squeezed => _held != null || (moving && _dragged);

  /// Whether, let go now, it folds away (under half of [minWidth]), or is running on to do so.
  bool closing(double minWidth) => switch ((_held, _run)) {
    (final held?, _) => held < minWidth / 2,
    (_, final run?) => _dragged && run.to == 0,
    _ => false,
  };

  /// How far open it is as it slides, 0 folded away to 1 open (squished, its width over its
  /// least).
  double get openness {
    if (_held == null && !moving) return _collapsed ? 0 : 1;
    return _whole <= 0 ? 1 : (value / _whole).clamp(0.0, 1.0);
  }

  /// Its width when open (as last dragged, at most [limit]).
  double get openWidth => math.min(_size, limit);

  set size(double width) {
    _size = width;
    notifyListeners();
  }

  @override
  double get value {
    if (_held case final held?) return held;
    if (_run case (:final from, :final to)) {
      // In whole points, as a drag's: the page beside it is laid out at each width.
      return (from + (to - from) * Motion.ease.transform(_slide.value)).roundToDouble();
    }
    return _collapsed ? 0 : openWidth;
  }

  /// Runs to where it belongs from [from], or is there at once.
  void _go(double from, {required Duration over, required bool animate}) {
    final to = _collapsed ? 0.0 : openWidth;
    _slide.stop();
    _run = animate && from != to ? (from: from, to: to) : null;
    if (moving) {
      _slide
        ..duration = over
        ..forward(from: 0);
    }
    _changed();
  }

  void _rest() {
    _run = null;
    _returning = false;
    _changed();
  }

  /// Opens ([shown]) or folds it away, sliding when [animate] (a slide under way turns round).
  void show(bool shown, {required bool animate}) {
    if (shown != _collapsed) {
      // Already so, or on its way.
      if (!animate && moving) _go(value, over: Duration.zero, animate: false);
      return;
    }
    final from = value;
    _held = null;
    _collapsed = !shown;
    _dragged = _returning = false;
    _whole = math.max(from, openWidth);
    _go(from, over: Motion.sheet, animate: animate);
  }

  /// A drag on the edge: the column [width] wide, at most [limit]; under [minWidth] too, down
  /// to nothing (squished: [letGo] decides).
  void dragTo(double width, {required double minWidth}) {
    _slide.stop();
    _run = null;
    _returning = false;
    _dragged = true;
    _whole = minWidth;
    // In whole points: the page beside it stays on the screen's pixels, its lines don't shimmer.
    final held = width.clamp(0.0, math.max(minWidth, limit)).roundToDouble();
    // As wide as it is held while it is at least its least width: the bar of screens follows.
    if (held >= minWidth) _size = held;
    _held = held;
    _changed();
  }

  /// The drag let go: under half its least width it runs on to its edge and folds away; under
  /// its least width it goes back to it; wider it stays. At once unless [animate].
  void letGo({required double minWidth, required bool animate}) {
    final held = _held;
    if (held == null) return;
    _held = null;
    _returning = settled.value && held >= minWidth / 2;
    _collapsed = held < minWidth / 2;
    if (!_collapsed) _size = math.max(held, minWidth);
    _go(held, over: Motion.move, animate: animate);
  }

  @override
  void dispose() {
    _disposed = true;
    grip.dispose();
    settled.dispose();
    _slide.dispose();
    super.dispose();
  }
}
