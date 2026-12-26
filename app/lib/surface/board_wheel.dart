import 'dart:math' as math;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/design.dart';
import 'board_viewport.dart';

/// The wheel and the trackpad move the board, whatever tool is picked (CANVAS.md §3): scroll
/// pans, gliding on when the trackpad is let go (macOS leaves that to the app); a pinch, or ⌘/⌃
/// with the wheel, zooms around the pointer.
class BoardWheel extends StatefulWidget {
  const BoardWheel({
    super.key,
    required this.viewport,
    required this.child,
    this.embedded = false,
    this.leaves,
  });

  final BoardViewport viewport;
  final Widget child;

  /// A board in a note: scrolling is the note's; only a pinch or ⌘/⌃-scroll zooms the board.
  final bool embedded;

  /// Where (in its own coordinates) scrolling is what's there, not the board's: a live card's
  /// body (a note card scrolls its note; the board doesn't move with it, internal 1159). A
  /// pinch or ⌘/⌃-scroll still zooms the board, as in [embedded].
  final bool Function(Offset local)? leaves;

  @override
  State<BoardWheel> createState() => _BoardWheelState();
}

class _BoardWheelState extends State<BoardWheel> {
  double _panZoomScale = 1;

  /// The trackpad's speed (null: no pan of the board's going on, or it became a pinch).
  VelocityTracker? _speed;

  /// The trackpad's gesture began where scrolling isn't the board's ([BoardWheel.leaves]).
  bool _panLeft = false;

  BoardViewport get _v => widget.viewport;

  void _signal(PointerSignalEvent e) {
    if (e is PointerScrollInertiaCancelEvent) {
      _v.hold(); // the trackpad touched while the board glides
      return;
    }
    final keys = HardwareKeyboard.instance;
    final zooms = keys.isMetaPressed || keys.isControlPressed;
    if (e is PointerScrollEvent && !zooms && (widget.embedded || _leaves(e.localPosition))) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (e) {
      if (e is PointerScrollEvent) {
        if (zooms) {
          _v.zoomAround(e.localPosition, math.exp(-e.scrollDelta.dy / _zoomStep));
        } else {
          _v.panBy(-_sideways(e));
        }
      } else if (e is PointerScaleEvent) {
        _v.zoomAround(e.localPosition, e.scale);
      }
    });
  }

  /// A Mac's mouse gives a turn in small steps, Windows and Linux a whole notch (100 or so) at once:
  /// there a notch zooms as much as ⌘+ does.
  static double get _zoomStep => usesCtrlKeys(defaultTargetPlatform) ? 450 : 200;

  /// Shift turns the wheel sideways: macOS does that itself, Windows and Linux leave it to the app.
  static Offset _sideways(PointerScrollEvent e) {
    final d = e.scrollDelta;
    final turns =
        usesCtrlKeys(defaultTargetPlatform) &&
        e.kind == PointerDeviceKind.mouse &&
        d.dx == 0 &&
        HardwareKeyboard.instance.isShiftPressed;
    return turns ? Offset(d.dy, 0) : d;
  }

  bool _leaves(Offset local) => widget.leaves?.call(local) ?? false;

  void _panZoomUpdate(PointerPanZoomUpdateEvent e) {
    final factor = e.scale / _panZoomScale;
    _panZoomScale = e.scale;
    final pans = !widget.embedded && !_panLeft;
    if (e.scale != 1) _speed = null;
    _speed?.addPosition(e.timeStamp, e.localPan);
    _v.gesture(e.localPosition, e.localPosition + (pans ? e.localPanDelta : Offset.zero), factor);
  }

  void _panZoomStart(PointerPanZoomStartEvent e) {
    _v.hold();
    _panZoomScale = 1;
    _panLeft = _leaves(e.localPosition);
    _speed = widget.embedded || _panLeft
        ? null
        : ScrollConfiguration.of(context).velocityTrackerBuilder(context)(e);
  }

  void _panZoomEnd(PointerPanZoomEndEvent e) {
    final speed = _speed;
    _speed = null;
    if (speed != null) _v.release(speed.getVelocity().pixelsPerSecond);
  }

  @override
  void initState() {
    super.initState();
    _v.glide = _glide;
  }

  @override
  void didUpdateWidget(BoardWheel old) {
    super.didUpdateWidget(old);
    if (old.viewport == _v) return;
    old.viewport.glide = null;
    _v.glide = _glide;
  }

  @override
  void dispose() {
    if (_v.glide == _glide) _v.glide = null;
    super.dispose();
  }

  Simulation? _glide(double speed) => AppScrollBehavior.glide(context, speed);

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: _signal,
    onPointerPanZoomStart: _panZoomStart,
    onPointerPanZoomUpdate: _panZoomUpdate,
    onPointerPanZoomEnd: _panZoomEnd,
    child: widget.child,
  );
}
