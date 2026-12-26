import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../design/design.dart';
import 'side_column_controller.dart';
import 'slide_edges.dart';

export 'side_column_controller.dart';

/// A column beside the page, for [SideColumns]: [side] in a column as wide as [column].
class SideColumn {
  const SideColumn({
    required this.key,
    required this.column,
    required this.minWidth,
    required this.onDragged,
    required this.side,
  });

  final Key key;
  final SideColumnController column;
  final double minWidth;

  /// A drag ended or was cancelled, with the column's width when it began.
  final ValueChanged<double> onDragged;

  final Widget side;
}

/// [main] between two columns, a 1 px rule between it and each that shows, with a grip in its middle
/// ([ResizeThumb]), and over the rule an edge that a drag resizes the column by, up to the
/// controller's limit. Past its least width the column follows the drag still, squished (its side
/// keeps its width, clipped at the outer edge) and fading; under half of it, about to fold away,
/// more (a tick marks it). Let go there, it runs on to its edge and folds away; let go before, it
/// goes back to its least width: as a split's side (internal 1173, after 1168). Dragged back out of its
/// edge, the same the other way. The grip drags it too, and grows while a pointer is on the edge or
/// the grip or a drag holds either. forui's `FResizable` has no folding away (internal 280).
///
/// Sliding, the side keeps its width; [main] is laid out in the room left at each step, as under a
/// drag: what is in it (a toolbar, Home's cards, a title) follows the column instead of jumping when
/// it stops.
class SideColumns extends StatelessWidget {
  const SideColumns({super.key, required this.leading, required this.trailing, required this.main});

  final SideColumn leading, trailing;
  final Widget main;

  @override
  Widget build(BuildContext context) {
    final left = leading.column, right = trailing.column;
    final columns = Stack(
      fit: StackFit.expand,
      children: [
        ListenableBuilder(
          listenable: Listenable.merge([left, right]),
          child: RepaintBoundary(child: main),
          builder: (context, child) => CustomSingleChildLayout(
            delegate: _MainPlace(left: left.beside, right: right.beside),
            child: child,
          ),
        ),
        _Column(leading, leading: true),
        _Column(trailing, leading: false),
      ],
    );
    return SlideEdges(left: left, right: right, child: columns);
  }
}

/// Where the main part goes: in the room between [left] and [right].
class _MainPlace extends SingleChildLayoutDelegate {
  const _MainPlace({required this.left, required this.right});

  final double left, right;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.tight(Size(math.max(0, constraints.maxWidth - left - right), constraints.maxHeight));

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(left, 0);

  @override
  bool shouldRelayout(_MainPlace old) => old.left != left || old.right != right;
}

/// A column at its edge of the window, with its rule, its edge and its grip.
class _Column extends StatelessWidget {
  const _Column(this.spec, {required this.leading});

  final SideColumn spec;
  final bool leading;

  /// How far the edge reaches into each side of the rule.
  static const _grab = 4.0;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: spec.column,
    child: RepaintBoundary(child: spec.side),
    builder: (context, side) {
      final SideColumn(:column, :minWidth) = spec;
      final width = column.value;
      // Squished under its least width by a drag, the side fades; about to fold away, more.
      final squish = column.squeezed && minWidth > 0 ? (1 - width / minWidth).clamp(0.0, 1.0) : 0.0;
      final open = math.max(width, math.max(minWidth, column.openWidth));
      Widget dragging(String name, {Widget? child}) => _ColumnEdge(
        key: ValueKey('${spec.key}-$name'),
        column: column,
        sign: leading ? 1 : -1,
        minWidth: minWidth,
        onDragged: spec.onDragged,
        child: child,
      );
      // [from] the window's edge.
      Widget at(double from, double width, Widget child, {Key? key}) => Positioned(
        key: key,
        top: 0,
        bottom: 0,
        left: leading ? from : null,
        right: leading ? null : from,
        width: width,
        child: child,
      );
      final thumb = ResizeThumb.hitSizeOf(context);
      return Stack(
        children: [
          at(
            0,
            width,
            ClipRect(
              key: spec.key,
              child: OverflowBox(
                // Against the page: narrower than its side, it clips it at the window's edge.
                alignment: leading ? Alignment.centerRight : Alignment.centerLeft,
                minWidth: open,
                maxWidth: open,
                child: AnimatedOpacity(
                  opacity: column.closing(minWidth) ? 0.35 : 1 - 0.5 * squish,
                  duration: context.motion(Motion.light),
                  child: side,
                ),
              ),
            ),
          ),
          if (width > 0)
            at(
              width,
              1,
              const SurfaceTheme(ThemeSurface.frame, child: Rule(vertical: true)),
              key: const ValueKey('rule'),
            ),
          at(width - _grab, 2 * _grab + 1, dragging('edge'), key: const ValueKey('edge')),
          // Kept while folded (only hidden): a drag that folds the column ends on it. Its middle is on
          // the rule's.
          at(
            width + 0.5 - thumb.width / 2,
            thumb.width,
            Center(
              child: dragging(
                'thumb',
                child: Opacity(
                  opacity: width > 0 ? 1 : 0,
                  child: ValueListenableBuilder(
                    valueListenable: column.grip,
                    builder: (context, active, _) =>
                        SurfaceTheme(ThemeSurface.frame, child: ResizeThumb(active: active)),
                  ),
                ),
              ),
            ),
            key: const ValueKey('thumb'),
          ),
        ],
      );
    },
  );
}

class _ColumnEdge extends StatefulWidget {
  const _ColumnEdge({
    super.key,
    required this.column,
    required this.sign,
    required this.minWidth,
    required this.onDragged,
    this.child,
  });

  /// What it draws (the grip); nothing on the bare edge.
  final Widget? child;

  final SideColumnController column;

  /// 1 when a drag to the right widens the column, -1 when it narrows it.
  final double sign;
  final double minWidth;
  final ValueChanged<double> onDragged;

  @override
  State<_ColumnEdge> createState() => _ColumnEdgeState();
}

class _ColumnEdgeState extends State<_ColumnEdge> {
  ({double width, double x})? _from;

  /// What this edge tells the column's grip: a pointer over it, a finger or a click held on it.
  late final _hover = (this, 'hover'), _held = (this, 'held');

  void _end() {
    widget.column.engage(_held, false);
    if (_from case final from?) {
      _from = null;
      widget.column.letGo(
        minWidth: widget.minWidth,
        animate: !(MediaQuery.maybeDisableAnimationsOf(context) ?? false),
      );
      widget.onDragged(from.width);
    }
  }

  @override
  void dispose() {
    widget.column.release([_hover, _held]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.resizeColumn,
    onEnter: (_) => widget.column.engage(_hover, true),
    onExit: (_) => widget.column.engage(_hover, false),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragDown: (_) => widget.column.engage(_held, true),
      onHorizontalDragStart: (d) => _from = (width: widget.column.value, x: d.globalPosition.dx),
      onHorizontalDragUpdate: (d) {
        final from = _from;
        if (from == null) return;
        final width = from.width + (d.globalPosition.dx - from.x) * widget.sign;
        final column = widget.column, was = column.closing(widget.minWidth);
        column.dragTo(width, minWidth: widget.minWidth);
        if (column.closing(widget.minWidth) != was) context.theme.hapticFeedback.selectionClick().ignore();
      },
      onHorizontalDragEnd: (_) => _end(),
      onHorizontalDragCancel: _end,
      child: widget.child,
    ),
  );
}
