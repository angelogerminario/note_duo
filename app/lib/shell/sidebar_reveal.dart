import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// The compact shell: [sidebar] and [inspector] are drawers over [page] (internal 1076). Showing one
/// slides it in from its side over the page, which stays where it is under a dim
/// ([ShellTokens.drawerScrim]), a strip of it ([peek]) showing beside the drawer: a tap there closes it.
/// Each hangs on the screen's own edge and stops short of the strip the folded Duo keeps on the other
/// side.
///
/// A swipe from the left screen edge on the page pulls the sidebar out, one from the right
/// edge the inspector (when [pageSwipe]: canvas pages say no), from a thumb-wide strip
/// ([ShellMetrics.pageEdgeSwipeWidth]); a swipe back on a drawer or the dim pushes it away.
/// The drawer follows the finger; released, a flick decides, otherwise the half it is on, and
/// it springs home at the finger's speed. Opened or closed by a button it takes
/// [Motion.slide]. Reduce Motion turns the slide into a fade. A drawer at rest out of sight
/// is not painted, can't be touched or focused; while one is shown the page takes no touches,
/// gives up the focus (the keyboard goes) and is hidden from screen readers.
class SidebarReveal extends StatefulWidget {
  const SidebarReveal({
    super.key,
    required this.sidebarShown,
    required this.onSidebarShown,
    required this.sidebar,
    required this.page,
    this.pageSwipe = true,
    this.sidebarSwipe = true,
    this.inspector,
    this.inspectorShown = false,
    this.onInspectorShown,
    this.over,
  });

  final bool sidebarShown;

  /// A swipe or a tap on the dim ended with the sidebar shown (true) or not.
  final ValueChanged<bool> onSidebarShown;

  final Widget sidebar;
  final Widget page;

  /// Whether a swipe from an edge of the page may reveal a side.
  final bool pageSwipe;

  /// Whether the page's left edge reveals the sidebar: not on a phone's Notes, whose Home is the
  /// sidebar's page and whose left edge goes back (`BackEdge`, internal 1179).
  final bool sidebarSwipe;

  /// The right side's panel, if any.
  final Widget? inspector;
  final bool inspectorShown;
  final ValueChanged<bool>? onInspectorShown;

  /// Built over everything as a drawer moves, how much of the sidebar and of the inspector
  /// shows (0 to 1).
  final Widget Function(BuildContext context, double sidebar, double inspector)? over;

  /// How much of the page shows beside a drawer, and a drawer's widest (the open Duo turned sideways).
  static const peek = 52.0, maxWidth = 380.0;

  /// A drawer's width in [room], the screen's width less the other side's safe area.
  static double widthIn(double room) => math.max(0, math.min(maxWidth, room - peek));

  @override
  State<SidebarReveal> createState() => _SidebarRevealState();
}

enum _Side { sidebar, inspector }

class _SidebarRevealState extends State<SidebarReveal> with SingleTickerProviderStateMixin {
  /// How much of the drawer is hidden: 0 = [_side] shown, 1 = the page alone.
  late final AnimationController _coverage = AnimationController(vsync: this, value: _wanted == null ? 1 : 0)
    ..addStatusListener(_statusChanged);

  /// The drawer out or moving, or the last one seen.
  late _Side _side = _wanted ?? _Side.sidebar;

  /// Whether the finger on screen is opening (true) or closing [_side]; null: none.
  bool? _opening;
  double _translation = 0;

  /// Where the drawer is heading (true = shown).
  late bool _target = _wanted != null;

  /// The drawers' width, from the last layout (read in gesture callbacks).
  double _width = 1;

  bool get _moving => _opening != null || _coverage.isAnimating;

  /// The side the widget asks for, if any.
  _Side? get _wanted => widget.inspectorShown && widget.inspector != null
      ? _Side.inspector
      : widget.sidebarShown
      ? _Side.sidebar
      : null;

  /// +1 when opening [_side] moves the finger rightwards (the sidebar), -1 otherwise.
  double get _sign => _side == _Side.sidebar ? 1 : -1;

  static const _flick = 400.0;
  static final _spring = SpringDescription.withDurationAndBounce(duration: Motion.slide);

  @override
  void didUpdateWidget(SidebarReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_opening != null) return;
    final wanted = _wanted;
    if (wanted == null) {
      if (_target) _settle(false);
    } else if (wanted != _side) {
      // The other side: the one out goes at once, the other comes in.
      _coverage.stop();
      _coverage.value = 1;
      _side = wanted;
      _settle(true);
    } else if (!_target) {
      _settle(true);
    }
  }

  @override
  void dispose() {
    _coverage.dispose();
    super.dispose();
  }

  void _statusChanged(AnimationStatus status) {
    if (_coverage.isAnimating) return;
    // A spring ends a hair short of its rest: put the edge exactly there.
    final end = _target ? 0.0 : 1.0;
    if (_opening == null && _coverage.value != end) _coverage.value = end;
    if (mounted) setState(() {});
  }

  void _start(_Side side, {required bool opening}) {
    _coverage.stop();
    setState(() {
      _side = side;
      _opening = opening;
      _translation = 0;
    });
  }

  void _drag(double delta) {
    final opening = _opening;
    if (opening == null) return;
    _translation += delta;
    final moved = (_translation * _sign / _width).clamp(-1.0, 1.0);
    _coverage.value = opening ? 1 - math.max(moved, 0) : math.max(-moved, 0);
  }

  void _end(double velocity) {
    if (_opening == null) return;
    final v = velocity * _sign;
    final shown = v > _flick
        ? true
        : v < -_flick
        ? false
        : _coverage.value < 0.5;
    _finish(shown, velocity);
  }

  void _cancel() {
    final opening = _opening;
    if (opening == null) return;
    _finish(!opening, 0);
  }

  void _finish(bool shown, double velocity) {
    setState(() => _opening = null);
    _settle(shown, velocity: velocity);
    if (_side == _Side.sidebar) {
      if (shown != widget.sidebarShown) widget.onSidebarShown(shown);
    } else if (shown != widget.inspectorShown) {
      widget.onInspectorShown?.call(shown);
    }
  }

  /// Moves the drawer to its resting place, keeping the finger's speed (px/s, + = right); without
  /// one, on [Motion.ease].
  void _settle(bool shown, {double velocity = 0}) {
    _target = shown;
    final end = shown ? 0.0 : 1.0;
    final now = _coverage.value;
    final distance = (end - now).abs();
    if (distance < 0.001) {
      _coverage.value = end;
      setState(() {});
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _coverage.animateTo(end, duration: Motion.appearTouch);
      return;
    }
    if (velocity == 0) {
      _coverage.animateTo(end, duration: Motion.slide, curve: Motion.ease);
      return;
    }
    // The drawer coming out lowers the coverage. Only speed toward the end counts, at most 12 times
    // the distance a second.
    final toward = end > now ? 1.0 : -1.0;
    final relative = velocity == 0
        ? 0.0
        : ((-velocity * _sign / _width) * toward / distance).clamp(0.0, 12.0);
    _coverage.animateWith(SpringSimulation(_spring, now, end, relative * distance * toward));
  }

  @override
  Widget build(BuildContext context) {
    final wanted = _wanted;
    final moving = _moving;
    final tokens = context.tokens;
    final safe = MediaQuery.paddingOf(context);
    final fade = MediaQuery.disableAnimationsOf(context);
    final pageEdge = tokens.metrics.pageEdgeSwipeWidth;
    final shown = ReverseAnimation(_coverage);
    return LayoutBuilder(
      builder: (context, box) {
        double widthOf(_Side side) => math.max(
          1,
          SidebarReveal.widthIn(box.maxWidth - (side == _Side.sidebar ? safe.right : safe.left)),
        );
        _width = widthOf(_side);
        Widget drawer(_Side which, Widget child) {
          final leading = which == _Side.sidebar, width = widthOf(which);
          final out = _side == which;
          final panel = SizedBox(
            width: width,
            child: DecoratedBox(
              decoration: BoxDecoration(color: tokens.sidebarBackground, boxShadow: tokens.drawerShadow),
              // Its content keeps clear of its own edge's safe area where it has to; the other side's is
              // not under it. Its row in the status bar's keeps the clock's room from its own edges
              // (internal 1100).
              child: MediaQuery.removePadding(
                context: context,
                removeLeft: !leading,
                removeRight: leading,
                child: TopBandBox(left: leading ? 0 : box.maxWidth - width, width: width, child: child),
              ),
            ),
          );
          return _Layer(
            covered: !out || (wanted != which && !moving),
            interactive: wanted == which,
            child: Align(
              alignment: leading ? Alignment.centerLeft : Alignment.centerRight,
              child: fade
                  ? FadeTransition(opacity: shown, child: panel)
                  : AnimatedBuilder(
                      animation: _coverage,
                      // Its shadow goes out of sight with it.
                      builder: (context, panel) => Transform.translate(
                        offset: Offset(
                          (leading ? -1 : 1) * _coverage.value * (width + SidebarReveal.peek),
                          0,
                        ),
                        child: panel,
                      ),
                      child: panel,
                    ),
            ),
          );
        }

        Widget strip(Key key, {required bool left, required _Side side}) => Positioned(
          left: left ? 0 : null,
          right: left ? null : 0,
          top: 0,
          bottom: 0,
          width: pageEdge,
          child: _edge(key, side, opening: true),
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            _Layer(
              covered: false,
              interactive: wanted == null,
              child: ExcludeSemantics(excluding: wanted != null && !moving, child: widget.page),
            ),
            if (wanted == null && widget.pageSwipe) ...[
              if (widget.sidebarSwipe) strip(const Key('reveal-edge-page'), left: true, side: _Side.sidebar),
              if (widget.inspector != null)
                strip(const Key('reveal-edge-page-right'), left: false, side: _Side.inspector),
            ],
            // The dim and the drawers; a swipe back on either pushes the drawer out away.
            _edge(
              null,
              _side,
              opening: false,
              enabled: wanted != null,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  IgnorePointer(
                    ignoring: wanted == null,
                    child: GestureDetector(
                      key: const Key('reveal-scrim'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (_opening == null) _finish(false, 0);
                      },
                      child: FadeTransition(
                        opacity: shown,
                        child: ColoredBox(color: tokens.drawerScrim),
                      ),
                    ),
                  ),
                  drawer(_Side.sidebar, widget.sidebar),
                  if (widget.inspector case final inspector?) drawer(_Side.inspector, inspector),
                ],
              ),
            ),
            if (widget.over case final over?)
              AnimatedBuilder(
                animation: _coverage,
                builder: (context, _) {
                  final out = 1 - _coverage.value;
                  return over(context, _side == _Side.sidebar ? out : 0, _side == _Side.inspector ? out : 0);
                },
              ),
          ],
        );
      },
    );
  }

  /// A sideways drag for [side]: from a screen-edge strip over the page ([opening]: it joins
  /// the gesture arena first, so a drag its way wins over the page's own, the tab strip or
  /// text), or around a drawer out and the dim (closing). A drag the other way and a tap go
  /// through to what is under it. Not [enabled], it only holds [child].
  Widget _edge(Key? key, _Side side, {required bool opening, bool enabled = true, Widget? child}) {
    // Rightwards opens the sidebar and closes the inspector.
    final sign = (side == _Side.sidebar) == opening ? 1.0 : -1.0;
    return RawGestureDetector(
      key: key,
      behavior: HitTestBehavior.translucent,
      gestures: {
        if (enabled)
          EdgeDragRecognizer: GestureRecognizerFactoryWithHandlers<EdgeDragRecognizer>(
            () => EdgeDragRecognizer(debugOwner: this),
            (drag) {
              drag
                ..sign = sign
                ..dragStartBehavior = DragStartBehavior.down
                ..onStart = ((_) => _start(side, opening: opening))
                ..onUpdate = ((d) => _drag(d.primaryDelta ?? d.delta.dx))
                ..onEnd = ((d) => _end(d.primaryVelocity ?? d.velocity.pixelsPerSecond.dx))
                ..onCancel = _cancel;
            },
          ),
      },
      child: child,
    );
  }
}

/// A sideways drag that claims the pointer only once it has moved its touch slop in one
/// direction ([sign]: +1 rightwards, -1 leftwards); the other way it never does, and the drag
/// goes to whoever else wants it. It starts only then, not on a still press.
class EdgeDragRecognizer extends HorizontalDragGestureRecognizer {
  EdgeDragRecognizer({super.debugOwner}) {
    onlyAcceptDragOnThreshold = true;
  }

  double sign = 1;

  @override
  bool hasSufficientGlobalDistanceToAccept(PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) =>
      globalDistanceMoved * sign > computeHitSlop(pointerDeviceKind, gestureSettings);
}

/// One layer of the reveal. At rest under the other ([covered]) it is not painted, its tickers
/// stop and screen readers skip it; while not [interactive] it takes no touches and gives up
/// the focus. The structure never changes, so the layer keeps its state.
class _Layer extends StatelessWidget {
  const _Layer({required this.covered, required this.interactive, required this.child});

  final bool covered;
  final bool interactive;
  final Widget child;

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: covered,
    child: TickerMode(
      enabled: !covered,
      child: IgnorePointer(
        ignoring: !interactive,
        child: ExcludeFocus(excluding: !interactive, child: child),
      ),
    ),
  );
}
