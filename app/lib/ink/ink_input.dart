import 'dart:async';
import 'dart:typed_data';

import 'package:duo_ui/duo_ui.dart' show FBuildContext;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:stylet/stylet.dart';

import 'ink_contact.dart';
import 'ink_environment.dart';
import 'ink_tool.dart';
import 'ink_viewport.dart';
import 'live_ink.dart';
import 'stroke_input.dart';

/// Raw pointers → strokes, erasing, pan and zoom, while a drawing tool is picked (CANVAS.md §3). No
/// gesture arena: the board's own input is off meanwhile.
///
/// | Input       | Pen / highlighter / eraser                             |
/// |-------------|--------------------------------------------------------|
/// | Pencil      | draws; always wins (see palms)                         |
/// | One finger  | draws until a Pencil is used; then pans, gated         |
/// | Two fingers | pan + zoom, gated (cancels a finger stroke)            |
/// | Mouse drag  | draws                                                  |
///
/// Palms. A touch is a palm (ignored until it lifts) when it is down while the Pencil lands,
/// lands while the Pencil writes or less than [pencilQuiet] after it lifted, or is at least
/// [palmRadius] wide (now or later). Any other touch is *pending* (it does nothing) until it
/// has moved [slop] and is [hold] old with the Pencil quiet: only then does it pan. So a hand
/// settling on the glass never moves the board, and nothing ever snaps back.
class InkInput extends StatefulWidget {
  const InkInput({
    super.key,
    required this.enabled,
    required this.tool,
    required this.ink,
    this.shape,
    required this.color,
    required this.width,
    required this.viewport,
    required this.live,
    required this.environment,
    required this.onStroke,
    required this.onErase,
    required this.onToggleEraser,
    required this.child,
    this.onPressed,
  });

  /// Off with the Select tool: the pointers are the board's.
  final bool enabled;
  final CanvasTool tool;

  /// What [tool] draws with (the pen's type, the highlighter, Shapes' fineliner); null for the
  /// eraser.
  final InkTool? ink;

  /// The shape Shapes drags out; null: free strokes.
  final InkShape? shape;

  /// The picked pen's color, resolved, and width.
  final Color color;
  final double width;
  final InkViewport viewport;
  final LiveInk live;
  final InkEnvironment environment;

  /// A stroke drawn: its tool, width and points in canvas coordinates.
  final void Function(InkTool tool, double width, Float64List points) onStroke;

  /// The eraser or the lasso (no [ink]): [InkErase.begin], then a canvas point and radius per
  /// sample, then the end.
  final InkErase onErase;

  /// The Pencil's double tap: the eraser, and back.
  final VoidCallback onToggleEraser;

  /// A pointer went down (the board takes the keyboard).
  final VoidCallback? onPressed;
  final Widget child;

  static const slop = 12.0, palmRadius = 35.0;
  static const hold = 100000, pencilQuiet = 500000; // µs

  @override
  State<InkInput> createState() => _InkInputState();
}

/// What the eraser does on the board: one undo step from [begin] to [end].
abstract interface class InkErase {
  void begin();
  void at(CanvasPoint point, double radius);
  void end({required bool commit});
}

class _InkInputState extends State<InkInput> {
  late final _input = StrokeInput(
    live: widget.live,
    viewport: widget.viewport,
    toLocal: _local,
    onStraightened: () => unawaited(context.theme.hapticFeedback.selectionClick()),
  );
  final _contacts = <int, InkContact>{};
  final _subscriptions = <StreamSubscription<Object>>[];
  InkContact? _stroke;

  /// The stroke going on traces (the eraser, the lasso: [InkInput.onErase]) instead of inking.
  bool _tracing = false;
  int _lastPencil = -(1 << 50);

  /// The pan's speed, for the view's glide after it.
  late final _speed = PanVelocity((e) => ScrollConfiguration.of(context).velocityTrackerBuilder(context)(e));

  InkViewport get _v => widget.viewport;
  ValueNotifier<bool> get _pencilUsed => widget.environment.pencilUsed;

  @override
  void initState() {
    super.initState();
    if (widget.environment.stylet case final stylet?) {
      _subscriptions
        ..add(stylet.nativeMotions.listen(_native))
        ..add(stylet.predictions.listen(_input.prediction))
        ..add(stylet.actions.listen(_action));
    }
  }

  @override
  void didUpdateWidget(InkInput old) {
    super.didUpdateWidget(old);
    if (!widget.enabled || old.tool != widget.tool || old.ink != widget.ink || old.shape != widget.shape) {
      if (_stroke != null) _endStroke(commit: false);
      if (!widget.enabled) _contacts.clear();
    }
  }

  @override
  void dispose() {
    _input.dispose();
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    super.dispose();
  }

  Offset _local(Offset global) {
    final box = context.findRenderObject() as RenderBox?;
    return box == null ? global : box.globalToLocal(global);
  }

  static bool _isStylus(PointerEvent e) =>
      e.kind == PointerDeviceKind.stylus || e.kind == PointerDeviceKind.invertedStylus;

  static double _pressure(PointerEvent e) {
    if (!_isStylus(e) || e.pressureMax <= e.pressureMin) return 0.5;
    return StrokeInput.curve((e.pressure - e.pressureMin) / (e.pressureMax - e.pressureMin));
  }

  /// UITouch.majorRadius in points: Flutter's iOS engine passes points and the framework then
  /// divides by the pixel ratio as if they were pixels, so multiply back.
  double _radius(PointerEvent e) => e.radiusMajor * MediaQuery.devicePixelRatioOf(context);

  // MARK: Pointer routing

  static void _mark(InkContact c, InkRole role) => c.role = role;

  void _down(PointerDownEvent e) {
    widget.onPressed?.call();
    if (_contacts.isEmpty) _v.hold();
    final now = e.timeStamp.inMicroseconds;
    final c = InkContact(
      pointer: e.pointer,
      kind: e.kind,
      start: e.localPosition,
      downTime: now,
      radius: _radius(e),
    );
    _contacts[e.pointer] = c;
    if (_isStylus(e)) {
      _pencilUsed.value = true;
      _lastPencil = now;
      if (_stroke?.isStylus ?? false) return _mark(c, InkRole.palm); // a second Pencil
      // The Pencil wins: a finger stroke was a hand; every touch on the glass is a resting hand.
      if (_stroke != null) _endStroke(commit: false);
      for (final other in _contacts.values) {
        if (other.isTouch) other.role = InkRole.palm;
      }
      return _beginStroke(c, e);
    }
    if (!c.isTouch) {
      // A mouse draws; with Space held it pans (the hand).
      final space = HardwareKeyboard.instance.logicalKeysPressed.contains(LogicalKeyboardKey.space);
      if (e.buttons == kPrimaryButton && _stroke == null && !space) return _beginStroke(c, e);
      return _mark(c, InkRole.pan);
    }
    if ((_stroke?.isStylus ?? false) || now - _lastPencil < InkInput.pencilQuiet) {
      return _mark(c, InkRole.palm);
    }
    if (c.radius >= InkInput.palmRadius) return _mark(c, InkRole.palm);
    final stroke = _stroke;
    if (stroke != null) {
      // A second finger: a pan or a pinch, not a stroke.
      _endStroke(commit: false);
      stroke.role = InkRole.pan;
      return _mark(c, InkRole.pan);
    }
    final alone = !_contacts.values.any((o) => o != c && o.role != InkRole.palm);
    if (!_pencilUsed.value && alone) return _beginStroke(c, e);
  }

  void _move(PointerMoveEvent e) {
    final c = _contacts[e.pointer];
    if (c == null) return;
    final now = e.timeStamp.inMicroseconds;
    if (c.role == InkRole.stroke) {
      if (c.isStylus) _lastPencil = now;
      c.moveTo(e.localPosition, _radius(e));
      return _strokeSample(e);
    }
    final wasPan = c.role == InkRole.pan;
    final before = wasPan ? _centroid() : Offset.zero;
    final spreadBefore = wasPan ? _spread(before) : 0.0;
    c.moveTo(e.localPosition, _radius(e));
    if (c.isTouch && c.role != InkRole.palm && c.radius >= InkInput.palmRadius) return _mark(c, InkRole.palm);
    if (c.role == InkRole.pending) return _promote(c, now);
    if (!wasPan) return;
    final after = _centroid(), spreadAfter = _spread(after);
    final pans = _contacts.values.where((o) => o.role == InkRole.pan).length;
    _v.gesture(before, after, pans > 1 && spreadBefore > 0 ? spreadAfter / spreadBefore : 1);
    _speed.add(e, after, pans);
  }

  /// A pending finger pans once it has moved, is old enough and the Pencil is quiet. It starts
  /// from where it is now: the movement that got it there is not applied (no jump).
  void _promote(InkContact c, int now) {
    if (c.travel < InkInput.slop ||
        now - c.downTime < InkInput.hold ||
        now - _lastPencil < InkInput.pencilQuiet) {
      return;
    }
    for (final o in _contacts.values) {
      if (o.isTouch && o.role == InkRole.pending) o.role = InkRole.pan;
    }
  }

  void _up(PointerUpEvent e) {
    final c = _contacts.remove(e.pointer);
    if (c?.role == InkRole.pan && _pans.isEmpty) _v.release(_speed.end(e.timeStamp));
    if (c == null || c.role != InkRole.stroke) return;
    if (c.isStylus) _lastPencil = e.timeStamp.inMicroseconds;
    _strokeSample(e);
    _endStroke(commit: true);
  }

  void _cancel(PointerCancelEvent e) {
    final c = _contacts.remove(e.pointer);
    if (c?.role == InkRole.pan && _pans.isEmpty) _speed.end(e.timeStamp);
    if (c?.role == InkRole.stroke) _endStroke(commit: false);
  }

  Iterable<InkContact> get _pans => _contacts.values.where((o) => o.role == InkRole.pan);

  Offset _centroid() {
    final pans = _pans.toList();
    return pans.isEmpty
        ? Offset.zero
        : pans.map((o) => o.at).reduce((a, b) => a + b) / pans.length.toDouble();
  }

  double _spread(Offset c) {
    final pans = _pans.toList();
    return pans.isEmpty ? 0 : pans.map((o) => (o.at - c).distance).reduce((a, b) => a + b) / pans.length;
  }

  // MARK: Strokes

  void _beginStroke(InkContact c, PointerDownEvent e) {
    c.role = InkRole.stroke;
    _stroke = c;
    final tool = widget.ink;
    if (tool == null) {
      _tracing = true;
      widget.onErase.begin();
      return _strokeSample(e);
    }
    _input.begin(
      stylus: c.isStylus,
      local: e.localPosition,
      pressure: _pressure(e),
      micros: e.timeStamp.inMicroseconds,
      tool: tool,
      color: widget.color,
      width: widget.width,
      shape: widget.shape,
    );
  }

  void _strokeSample(PointerEvent e) {
    if (widget.live.active) return _input.sample(e.localPosition, _pressure(e), e.timeStamp.inMicroseconds);
    if (!_tracing) return;
    if (widget.tool == CanvasTool.eraser) {
      widget.live
        ..eraser = e.localPosition
        ..changed();
    }
    final world = _v.toWorld(e.localPosition);
    widget.onErase.at(CanvasPoint(world.dx, world.dy), LivePainter.eraserRadius / _v.scale);
  }

  void _endStroke({required bool commit}) {
    _stroke = null;
    if (!widget.live.active) {
      // The eraser's ring.
      widget.live.end();
      if (_tracing) {
        _tracing = false;
        widget.onErase.end(commit: commit);
      }
      return;
    }
    final live = widget.live, inkTool = live.tool, width = live.width;
    final points = _input.finish();
    if (commit && points.isNotEmpty) widget.onStroke(inkTool, width, points);
  }

  // MARK: The Pencil's native data

  void _native(StylusMotionEvent n) {
    if (widget.enabled && widget.ink != null) _input.native(n);
  }

  /// Only while a drawing tool is picked: in Select it would switch to drawing unasked.
  void _action(StylusActionEvent a) {
    if (!widget.enabled) return;
    final done = a.phase == StylusActionPhase.discrete || a.phase == StylusActionPhase.ended;
    if (a.action == StylusAction.doubleTap && done && a.preferredAction != StylusPreferredAction.ignore) {
      widget.onToggleEraser();
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: widget.enabled ? _down : null,
    onPointerMove: widget.enabled ? _move : null,
    onPointerUp: widget.enabled ? _up : null,
    onPointerCancel: widget.enabled ? _cancel : null,
    child: widget.child,
  );
}
