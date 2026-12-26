import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../ink/ink_viewport.dart';

/// Where a view may go: a paper canvas keeps its pages in view (`paper_view.dart`).
abstract interface class ViewLimits {
  /// The least zoom.
  double get minScale;

  /// [offset] at [scale] moved back inside the limits.
  Offset clamp(double scale, Offset offset);
}

/// Where the board looks: screen = canvas × [scale] + [offset]. Zoom 2 %–3000 %. With [limits] (a paper
/// canvas) every move stays inside them. A pan let go glides on as the platform's lists do ([glide]).
class BoardViewport extends ChangeNotifier implements InkViewport {
  BoardViewport({double scale = 1, Offset offset = Offset.zero}) : _scale = scale, _offset = offset;

  static const minScale = 0.02, maxScale = 30.0;

  double _scale;
  Offset _offset;
  ViewLimits? limits;
  Ticker? _glide;

  /// How a pan let go at a speed glides on, from 0 (`BoardWheel` gives it the platform's); null or
  /// answering null: it stops where it is.
  Simulation? Function(double speed)? glide;

  @override
  double get scale => _scale;
  @override
  Offset get offset => _offset;

  /// Canvas → screen, for the layers drawn in canvas points.
  Matrix4 get transform =>
      Matrix4(_scale, 0, 0, 0, 0, _scale, 0, 0, 0, 0, 1, 0, _offset.dx, _offset.dy, 0, 1);

  @override
  Offset toWorld(Offset screen) => (screen - _offset) / _scale;
  Offset toScreen(Offset world) => world * _scale + _offset;

  /// The canvas rectangle a view of [size] shows.
  Rect visibleWorld(Size size) =>
      Rect.fromPoints(toWorld(Offset.zero), toWorld(size.bottomRight(Offset.zero)));

  double get _least => limits?.minScale ?? minScale;

  /// [notify] false: during a build (the first fit), nothing listening needs to know yet.
  void set(double scale, Offset offset, {bool notify = true}) {
    _stop();
    _put(scale, offset, notify: notify);
  }

  void _put(double scale, Offset offset, {bool notify = true}) {
    _scale = scale.clamp(_least, maxScale);
    _offset = limits?.clamp(_scale, offset) ?? offset;
    if (notify) notifyListeners();
  }

  /// Where [set] would put the view: inside the limits.
  ({double scale, Offset offset}) limited(double scale, Offset offset) {
    final s = scale.clamp(_least, maxScale);
    return (scale: s, offset: limits?.clamp(s, offset) ?? offset);
  }

  @override
  void release(Offset velocity) {
    _stop();
    final speed = velocity.distance, way = speed == 0 ? null : glide?.call(speed);
    if (way == null) return;
    final from = _offset, direction = velocity / speed;
    _glide = Ticker((elapsed) {
      final t = elapsed.inMicroseconds / Duration.microsecondsPerSecond, before = _offset;
      _put(_scale, from + direction * way.x(t));
      if (way.isDone(t) || (t > 0.05 && _offset == before)) _stop();
    }, debugLabel: 'board glide')..start();
  }

  @override
  bool hold() => _stop();

  bool _stop() {
    final glide = _glide;
    if (glide == null) return false;
    _glide = null;
    glide.dispose();
    return true;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void panBy(Offset delta) => set(_scale, _offset + delta);

  /// Zooms by [factor] keeping the canvas point under [focal] in place.
  void zoomAround(Offset focal, double factor) => gesture(focal, focal, factor);

  /// One step of a two-finger gesture: the canvas point under [from] goes to [to], scaled.
  @override
  void gesture(Offset from, Offset to, double factor) {
    final next = (_scale * factor).clamp(_least, maxScale);
    final world = toWorld(from);
    set(next, to - world * next);
  }

  /// The view showing [rect] whole in a view of [size] inside [room], at most at 100 %.
  static ({double scale, Offset offset}) fitView(CanvasRect rect, Size size, EdgeInsets room) {
    final inner = room.deflateRect(Offset.zero & size);
    // A view too small for its room: the least zoom, in the middle.
    double across(double view, double content) => view <= 0 ? 0 : view / math.max(content, 1);
    final scale = math
        .min(across(inner.width, rect.width), across(inner.height, rect.height))
        .clamp(minScale, 1.0);
    final middle = Offset(rect.left + rect.width / 2, rect.top + rect.height / 2);
    return (scale: scale, offset: inner.center - middle * scale);
  }

  /// Shows [rect] whole in a view of [size], at most at 100 %.
  void fit(CanvasRect rect, Size size, {double padding = 48, bool notify = true}) {
    final view = fitView(rect, size, EdgeInsets.all(padding));
    set(view.scale, view.offset, notify: notify);
  }
}
