import 'dart:async';

import 'package:flutter/widgets.dart';

import '../design/design.dart';
import 'toolbar_edge.dart';
import 'toolbar_stand.dart';

/// Puts a drawing toolbar on its edge of the page ([ToolbarStand]). Dragged by its bar, it follows the
/// finger and turns upright near a side; let go, it springs onto that edge, which is told ([onEdge]) and
/// kept. An edge picked in a menu: it glides there.
class ToolbarDock extends StatefulWidget {
  const ToolbarDock({
    super.key,
    required this.stand,
    required this.insets,
    required this.onEdge,
    required this.builder,
    this.onDrag,
  });

  final ToolbarStand stand;

  /// What a bar on an edge keeps free around it.
  final EdgeInsets Function(ToolbarEdge edge) insets;
  final ValueChanged<ToolbarEdge> onEdge;

  /// The bar is taken: its panel goes.
  final VoidCallback? onDrag;

  /// The toolbar on an edge; `grip` wraps the bar (not its panel) in what drags it.
  final Widget Function(BuildContext context, ToolbarEdge edge, Widget Function(Widget bar) grip) builder;

  @override
  State<ToolbarDock> createState() => _ToolbarDockState();
}

class _ToolbarDockState extends State<ToolbarDock> with SingleTickerProviderStateMixin {
  late final _snap = AnimationController(vsync: this, duration: Motion.toolbar, value: 1);

  /// How far a finger goes from the bar's edge before it takes a phone's bar to another: the bar is
  /// nearly as long as the screen, its end buttons always near a side.
  static const _loose = 2 * ToolbarMetrics.height;

  /// The edge it would land on while it is dragged.
  ToolbarEdge? _dragging;

  /// The edge just dragged to, until the kept one says so too.
  ToolbarEdge? _placed;

  /// While dragged: where the bar's middle is from the finger, and where it is (kept on the page).
  Offset _grab = Offset.zero, _center = Offset.zero;

  final _barKey = GlobalKey();

  /// Where a glide starts, from the bar's place on its edge.
  Offset _from = Offset.zero;

  /// The page, as last laid out.
  Size _size = Size.zero;

  ToolbarEdge get _edge => _placed ?? widget.stand.edge;

  @override
  void didUpdateWidget(ToolbarDock old) {
    super.didUpdateWidget(old);
    final before = old.stand, now = widget.stand;
    if (before == now) return;
    final from = _placed ?? before.edge;
    _placed = null;
    // Another window (the Duo folded): it is simply there.
    if (before.phone != now.phone || _dragging != null || from == now.edge) return;
    _glide(_docked(from), now.edge);
  }

  @override
  void dispose() {
    _snap.dispose();
    super.dispose();
  }

  Rect _room(ToolbarEdge edge) => widget.insets(edge).deflateRect(Offset.zero & _size);

  /// The bar, as last laid out: a page being laid out can't ask.
  Size _bar = Size.zero;

  void _measure() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final box = _barKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) _bar = box.size;
  });

  /// The middle of the bar resting on [edge].
  Offset _docked(ToolbarEdge edge) {
    final room = _room(edge), center = dockedCenter(edge, room);
    if (!widget.stand.inStrip(edge)) return center;
    final length = _bar.longestSide.clamp(0.0, room.height.clamp(0.0, double.infinity));
    return Offset(center.dx, room.bottom - length / 2);
  }

  /// From [from] (the bar's middle) to its place on [edge]; at once with Reduce Motion.
  void _glide(Offset from, ToolbarEdge edge) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _from = still ? Offset.zero : from - _docked(edge);
    unawaited(_snap.forward(from: 0));
  }

  Offset _local(Offset global) => (context.findRenderObject()! as RenderBox).globalToLocal(global);

  /// [center] moved so the whole bar stays in [edge]'s room (over the page, not its top).
  Offset _kept(Offset center, ToolbarEdge edge) {
    final size = _bar, room = _room(edge);
    double keep(double v, double low, double high) => low > high ? (low + high) / 2 : v.clamp(low, high);
    return Offset(
      keep(center.dx, room.left + size.width / 2, room.right - size.width / 2),
      keep(center.dy, room.top + size.height / 2, room.bottom - size.height / 2),
    );
  }

  void _start(DragStartDetails details) {
    widget.onDrag?.call();
    final edge = _edge, at = _local(details.globalPosition);
    setState(() {
      _dragging = edge;
      _center = _docked(edge);
      _grab = _center - at;
    });
    _snap.value = 1;
  }

  void _move(DragUpdateDetails details) {
    final now = _dragging;
    if (now == null) return;
    final at = _local(details.globalPosition);
    final held = widget.stand.isPhone && edgeDistance(now, at, _size) < _loose;
    final edge = held ? now : nearestEdge(at, _size);
    setState(() {
      // Turned upright (or back): its middle under the finger.
      if (edge.axis != now.axis) _grab = Offset.zero;
      _dragging = edge;
      _center = _kept(at + _grab, edge);
    });
  }

  void _end([DragEndDetails? _]) {
    final edge = _dragging;
    if (edge == null) return;
    unawaited(context.theme.hapticFeedback.selectionClick());
    setState(() {
      _dragging = null;
      _placed = edge == widget.stand.edge ? null : edge;
      _glide(_center, edge);
    });
    if (_placed != null) widget.onEdge(edge);
  }

  Widget _grip(Widget bar) => GestureDetector(
    key: _barKey,
    onPanStart: _start,
    onPanUpdate: _move,
    onPanEnd: _end,
    onPanCancel: _end,
    child: bar,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _size = box.biggest;
      return AnimatedBuilder(
        animation: _snap,
        builder: (context, _) {
          _measure();
          final edge = _dragging ?? _edge, moving = _dragging != null || _snap.isAnimating;
          final offset = _dragging != null
              ? _center - _docked(edge)
              : _from * (1 - Motion.spring.transform(_snap.value));
          return AnimatedPadding(
            // The keyboard's room; a bar on the move glides by itself.
            duration: moving ? Duration.zero : Motion.toolbar,
            curve: Motion.spring,
            padding: widget.insets(edge),
            child: Align(
              alignment: widget.stand.inStrip(edge) ? Alignment(edge.alignment.x, 1) : edge.alignment,
              child: Transform.translate(offset: offset, child: widget.builder(context, edge, _grip)),
            ),
          );
        },
      );
    },
  );
}
