import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:stylet/stylet.dart';

import 'ink_viewport.dart';
import 'live_ink.dart';

/// Builds the stroke being drawn from Flutter's pointer events and the Pencil's native samples.
///
/// Ink is final once drawn: points are only appended (UIKit's refined pressure isn't applied
/// to points already drawn), and the prediction is a separate tail ([LiveInk.predicted]) that
/// never reshapes real ink. Flutter's and stylet's copies of a sample merge by timestamp: one
/// at or before the newest is skipped. UIKit hands touches to gesture recognizers before the
/// view, so stylet's coalesced samples arrive first and Flutter's own is the duplicate.
///
/// A shape (CANVAS.md §2 "Shapes") is dragged out instead: its points follow the last sample.
/// A free stroke held still for [holdTime] after [holdTravel] becomes a straight line from its
/// start, whose end then follows the samples ("Hold to straighten").
class StrokeInput {
  StrokeInput({required this.live, required this.viewport, required this.toLocal, this.onStraightened});

  final LiveInk live;
  final InkViewport viewport;
  final Offset Function(Offset global) toLocal;

  /// A held stroke just became straight (a tick under the finger).
  final VoidCallback? onStraightened;

  /// How long a stroke is held still, within [holdStill] screen points, to straighten it, and
  /// how far it must have gone first (a dot held down stays a dot).
  static const holdTime = Duration(milliseconds: 500);
  static const holdStill = 4.0, holdTravel = 24.0;

  /// How far ahead the predicted tail may reach.
  static const predictMs = 8;

  bool _stylus = false;
  bool _hasNative = false;
  int _last = -1;
  final List<(int, double, double)> _recent = [];
  final List<StylusMotionEvent> _early = [];

  InkShape? _shape;
  CanvasPoint _origin = const CanvasPoint(0, 0);
  bool _straight = false;
  Timer? _hold;
  Offset? _holdAt;
  double _travel = 0;

  /// A resting Pencil reads about a quarter of its range: spread that over 0…1.
  static double curve(double normalized) => (normalized / 0.6).clamp(0.05, 1.0);

  void begin({
    required bool stylus,
    required Offset local,
    required double pressure,
    required int micros,
    required InkTool tool,
    required Color color,
    required double width,
    InkShape? shape,
  }) {
    _stylus = stylus;
    _hasNative = false;
    _last = -1;
    _recent.clear();
    _reset();
    _shape = shape;
    final world = viewport.toWorld(local);
    _origin = CanvasPoint(world.dx, world.dy);
    live.begin(tool, color, width);
    sample(local, pressure, micros);
    final early = [..._early];
    _early.clear();
    early.forEach(native);
  }

  /// A sample from Flutter's pointer event.
  void sample(Offset local, double pressure, int micros) {
    if (_add(local, pressure, micros)) _afterSample();
  }

  /// The stroke's points, dropping only those that change the line by less than a tenth of a
  /// screen point (the file keeps tenths of a canvas point: lifting changes nothing visible).
  Float64List finish() {
    final points = live.points.toList(), exact = _shape != null || _straight;
    _reset();
    live.end();
    return exact ? points : InkGeometry.simplify(points, 0.1 / viewport.scale);
  }

  void cancel() {
    _reset();
    live.end();
  }

  /// Its owner goes: no hold fires after it.
  void dispose() => _hold?.cancel();

  void _reset() {
    _hold?.cancel();
    _hold = null;
    _holdAt = null;
    _travel = 0;
    _straight = false;
    _shape = null;
  }

  /// A free stroke's hold: the timer starts again each time it moves on.
  void _watch(Offset local) {
    final at = _holdAt;
    if (at != null && (local - at).distance <= holdStill) return;
    if (at != null) _travel += (local - at).distance;
    _holdAt = local;
    _hold?.cancel();
    _hold = Timer(holdTime, _straighten);
  }

  void _straighten() {
    if (!live.active || _shape != null || _straight || _travel < holdTravel) return;
    _straight = true;
    live
      ..points.replace(straightened(live.points.toList()))
      ..predicted = Float64List(0)
      ..changed();
    onStraightened?.call();
  }

  /// Once the Pencil's native samples flow, a sample no newer than the last is a copy.
  bool _add(Offset local, double pressure, int micros) {
    if (_hasNative && micros <= _last) return false;
    final world = viewport.toWorld(local), at = CanvasPoint(world.dx, world.dy);
    if (_shape case final shape?) {
      live.points.replace(shapePoints(shape, _origin, at, width: live.width));
    } else if (_straight) {
      live.points.replace(straightened(live.points.toList(), end: at));
    } else {
      live.points.add(world.dx, world.dy, pressure);
      _watch(local);
    }
    if (micros > _last) _last = micros;
    _recent.add((micros, local.dx, local.dy));
    if (_recent.length > 16) _recent.removeAt(0);
    return true;
  }

  void _afterSample() {
    // A shape or a straight line has no tail: its end is where the pointer is.
    if (_shape != null || _straight) {
      live.predicted = Float64List(0);
    } else if (!(_stylus && _hasNative)) {
      // With the Pencil's native data, UIKit's prediction replaces the tail.
      _dartTail();
    }
    live.changed();
  }

  /// Straight on from the last ~20 ms of samples, [predictMs] ahead, at most 30 points.
  void _dartTail() {
    if (_recent.length < 2) {
      live.predicted = Float64List(0);
      return;
    }
    final (t1, x1, y1) = _recent.last;
    var i = _recent.length - 2;
    while (i > 0 && t1 - _recent[i].$1 < 20000) {
      i--;
    }
    final (t0, x0, y0) = _recent[i];
    final dt = (t1 - t0) / 1e6;
    if (dt <= 0) return;
    const ahead = predictMs / 1000;
    var dx = (x1 - x0) / dt * ahead, dy = (y1 - y0) / dt * ahead;
    final length = math.sqrt(dx * dx + dy * dy);
    if (length > 30) {
      dx *= 30 / length;
      dy *= 30 / length;
    }
    final p = live.points.pressure(live.points.length - 1);
    final end = viewport.toWorld(Offset(x1 + dx, y1 + dy));
    live.predicted = Float64List.fromList([end.dx, end.dy, p]);
  }

  // MARK: stylet

  /// Coalesced samples (240 Hz for the Pencil): every one becomes a point.
  void native(StylusMotionEvent n) {
    if (n.tool != StylusTool.pen) return;
    if (!live.active) {
      if (n.phase == StylusPhase.down) _early.clear();
      if (n.phase == StylusPhase.down || n.phase == StylusPhase.move) _early.add(n);
      if (_early.length > 32) _early.removeAt(0);
      return;
    }
    if (!_stylus) return;
    if (n.phase != StylusPhase.down && n.phase != StylusPhase.move && n.phase != StylusPhase.up) return;
    _hasNative = true;
    final pressure = n.normalizedPressure == null ? 0.5 : curve(n.normalizedPressure!);
    if (_add(toLocal(n.position), pressure, n.timeStamp.inMicroseconds)) _afterSample();
  }

  /// UIKit's predicted samples, cut at [predictMs] past the newest real one.
  void prediction(StylusPredictionEvent e) {
    if (!live.active || !_stylus || _shape != null || _straight) return;
    _hasNative = true;
    final limit = _last + predictMs * 1000;
    final out = <double>[];
    for (final s in e.samples) {
      if (s.timeStamp.inMicroseconds > limit) break;
      final world = viewport.toWorld(toLocal(s.position));
      out.addAll([world.dx, world.dy, s.normalizedPressure == null ? 0.5 : curve(s.normalizedPressure!)]);
    }
    live
      ..predicted = Float64List.fromList(out)
      ..changed();
  }
}
