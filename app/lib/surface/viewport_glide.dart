import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'board_viewport.dart';

/// Where the board looks: its scale and offset ([BoardViewport]'s).
typedef BoardView = ({double scale, Offset offset});

/// Moves a [BoardViewport] to a view with a quick spring, damped so the board doesn't bounce. A
/// new view while it moves keeps its speed; anything else moving the board (a hand) stops it.
class ViewportGlide {
  ViewportGlide(this.viewport, TickerProvider vsync) {
    _ticker = vsync.createTicker(_tick);
  }

  final BoardViewport viewport;
  late final Ticker _ticker;

  static const _stiffness = 860.0;
  static final _damping = 2 * 0.9 * math.sqrt(_stiffness);

  // Log scale, offset, their speeds, the view it goes to, the view it last set.
  var _scale = 0.0, _scaleSpeed = 0.0;
  var _offset = Offset.zero, _offsetSpeed = Offset.zero;
  BoardView? _to;
  BoardView? _set;
  Duration _last = Duration.zero;

  bool get moving => _ticker.isActive;

  /// Where the board will be when it stops: the view it glides to, or where it is.
  BoardView get destination => _to ?? (scale: viewport.scale, offset: viewport.offset);

  void to(BoardView view) {
    view = viewport.limited(view.scale, view.offset); // a paper canvas's pages stay in view
    final at = (scale: viewport.scale, offset: viewport.offset);
    if (!moving || at != _set) {
      if (_near(view, at)) return stop();
      _scale = math.log(at.scale);
      _offset = at.offset;
      _scaleSpeed = 0;
      _offsetSpeed = Offset.zero;
      _last = Duration.zero;
      _ticker
        ..stop()
        ..start();
    }
    _to = view;
  }

  void stop() {
    _ticker.stop();
    _to = null;
    _set = null;
  }

  void dispose() => _ticker.dispose();

  static bool _near(BoardView a, BoardView b) =>
      (a.scale - b.scale).abs() < 1e-4 && (a.offset - b.offset).distance < 0.5;

  void _tick(Duration elapsed) {
    final to = _to;
    if (to == null || (_set != null && (scale: viewport.scale, offset: viewport.offset) != _set)) {
      return stop(); // moved by something else
    }
    var dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 1 / 30);
    _last = elapsed;
    final targetScale = math.log(to.scale);
    while (dt > 0) {
      final h = math.min(dt, 1 / 240);
      dt -= h;
      _scaleSpeed += (-_stiffness * (_scale - targetScale) - _damping * _scaleSpeed) * h;
      _scale += _scaleSpeed * h;
      _offsetSpeed += (-(_offset - to.offset) * _stiffness - _offsetSpeed * _damping) * h;
      _offset += _offsetSpeed * h;
    }
    final settled =
        (_scale - targetScale).abs() < 1e-4 &&
        (_offset - to.offset).distance < 0.3 &&
        _offsetSpeed.distance < 2 &&
        _scaleSpeed.abs() < 1e-3;
    if (settled) {
      viewport.set(to.scale, to.offset);
      return stop();
    }
    viewport.set(math.exp(_scale), _offset);
    _set = (scale: viewport.scale, offset: viewport.offset);
  }
}
