import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Scrolls at a controlled speed while a drag (floating cursor, handle, long-press) sits near
/// the top or bottom edge of the viewport, as iOS text views do. Speed grows with how deep the
/// point is in the edge zone. Without this, keeping the caret visible feeds back on itself:
/// the finger stays put, the text moves under it, the caret moves again, and the page races.
class EdgeScroller {
  EdgeScroller({required this.vsync, required this.controller, required this.viewport});

  final TickerProvider vsync;
  final ScrollController controller;
  final RenderBox? Function() viewport;

  static const _zone = 56.0; // px from each edge
  static const _maxSpeed = 900.0; // px/s at the very edge

  Ticker? _ticker;
  Offset? _point;
  VoidCallback? _onTick;
  Duration _last = Duration.zero;

  /// The drag is at [point] (global); [onTick] re-applies the drag after each scroll step.
  void update(Offset point, VoidCallback onTick) {
    _point = point;
    _onTick = onTick;
    if (_velocity() == 0) return stop();
    if (_ticker?.isActive ?? false) return;
    _ticker ??= vsync.createTicker(_tick);
    _last = Duration.zero;
    _ticker!.start();
  }

  void stop() {
    _ticker?.stop();
    _point = null;
    _onTick = null;
  }

  void dispose() => _ticker?.dispose();

  double _velocity() {
    final box = viewport();
    final point = _point;
    if (box == null || point == null || !box.hasSize) return 0;
    final top = box.localToGlobal(Offset.zero).dy;
    final bottom = top + box.size.height;
    double depth;
    if (point.dy < top + _zone) {
      depth = -((top + _zone - point.dy) / _zone);
    } else if (point.dy > bottom - _zone) {
      depth = (point.dy - (bottom - _zone)) / _zone;
    } else {
      return 0;
    }
    depth = depth.clamp(-1.0, 1.0);
    return _maxSpeed * depth * depth.abs(); // gentle near the zone's inner edge
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final v = _velocity();
    if (v == 0 || !controller.hasClients) return stop();
    final position = controller.position;
    final next = (position.pixels + v * dt).clamp(position.minScrollExtent, position.maxScrollExtent);
    if (next == position.pixels) return;
    controller.jumpTo(next);
    // After the jump has laid out, map the (unchanged) drag point onto the new text.
    final onTick = _onTick;
    if (onTick != null) SchedulerBinding.instance.addPostFrameCallback((_) => onTick());
  }
}
