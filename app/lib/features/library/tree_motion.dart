import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'stuck_folders.dart';
import 'tree_rows.dart';
import 'tree_shown.dart';

/// A sliver of tree rows whose changes move as the toolbar's buttons do (internal
/// 434): rows that appear (a folder opened, a file added) make their room,
/// then each comes out of a blur, springing up from its start, a little after the one above
/// it; rows that go (a folder closed) blur and shrink away, then give their room back, before
/// they leave the list. forui's nesting sidebar items keep every row, shown or not, and lay
/// out all of them; this list holds only the shown ones, so it keeps a closed folder's rows
/// until they have gone.
///
/// Every row is [extent] tall, so the list knows where each one is: it can bring one far away
/// into view ([show]) without building the rows on the way, and, given a [band], keep the row of
/// the folder scrolled into at the top ([StuckFolders]).
///
/// However many rows come or go, only those seen as they do are built ([gatherUnseen]).
///
/// Nothing moves while [animate] is off (a filter typed: the rows change at each key) nor on
/// the build that turns it back on, nor with Reduce Motion.
class AnimatedTreeRows<R> extends StatefulWidget {
  const AnimatedTreeRows({
    super.key,
    required this.rows,
    required this.keyOf,
    required this.itemBuilder,
    required this.extent,
    this.animate = true,
    this.show,
    this.onShown,
    this.covered = 0,
    this.band,
    this.side = 0,
    this.levelOf,
    this.stuckBuilder,
    this.lookOf,
  }) : assert(band == null || (levelOf != null && stuckBuilder != null));

  final List<R> rows;

  /// A row's identity across builds (its path).
  final Object Function(R row) keyOf;
  final Widget Function(R row) itemBuilder;
  final double extent;
  final bool animate;

  /// The key of a row to bring into view, once it is in the list and nothing moves; a row already
  /// in view stays where it is. Then [onShown].
  final Object? show;
  final VoidCallback? onShown;

  /// How much of the scroll view's bottom something floats over: a row there isn't in view.
  final double covered;

  /// Where the folder scrolled into keeps its row; none: it scrolls away.
  final StuckBand? band;

  /// The room beside the rows, which the band covers too.
  final double side;

  /// How deep a row is, and a folder's row in the band: `toRow` scrolls back to the row itself, as
  /// it is about to close.
  final int Function(R row)? levelOf;
  final Widget Function(BuildContext context, R row, VoidCallback toRow)? stuckBuilder;

  /// All that [itemBuilder] makes a row from, by value: while it is the same, so is the row, and it isn't
  /// built again. None: each row is made again with this widget.
  final Object Function(R row)? lookOf;

  static const duration = Motion.tree;

  /// A row's part of the motion: each next row starts [_stagger] later (up to the
  /// [_staggered]th), and comes in over [_inSpan] or goes over [_outSpan] of it.
  static const _stagger = 0.035, _staggered = 10, _inSpan = 0.6, _outSpan = 0.4;
  static const _spring = SpringCurve(seconds: 0.42 * _inSpan);

  @override
  State<AnimatedTreeRows<R>> createState() => _AnimatedTreeRowsState<R>();
}

class _AnimatedTreeRowsState<R> extends State<AnimatedTreeRows<R>> with TickerProviderStateMixin {
  late List<ShownRow<R>> _shown = [for (final r in widget.rows) ShownRow(r)];
  final _motions = <RowMotion>{};
  Map<Object, int> _indexOf = {};
  RowTree? _tree;

  @override
  void didUpdateWidget(AnimatedTreeRows<R> old) {
    super.didUpdateWidget(old);
    if (identical(old.rows, widget.rows)) return;
    final moving = widget.animate && old.animate && !MediaQuery.disableAnimationsOf(context);
    if (!moving) {
      _stopAll();
      _shown = [for (final r in widget.rows) ShownRow(r)];
      return;
    }
    _shown = _gathered(_merge(widget.rows));
  }

  /// [rows] with those that move out of view gathered: they come back once their room is whole.
  List<ShownRow<R>> _gathered(List<ShownRow<R>> rows) {
    final sliver = context.findRenderObject(), position = Scrollable.maybeOf(context)?.position;
    if (_motions.isEmpty || sliver is! RenderSliver || position == null) return rows;
    if (!position.hasPixels || !position.hasViewportDimension) return rows;
    final top = position.pixels - sliver.constraints.precedingScrollExtent;
    return gatherUnseen(rows, extent: widget.extent, top: top, bottom: top + position.viewportDimension);
  }

  /// The new rows, with the ones that just went kept in their places to shrink away.
  List<ShownRow<R>> _merge(List<R> rows) {
    final shown = ungathered(_shown);
    final before = {for (final s in shown) widget.keyOf(s.row): s};
    final now = {for (final (i, r) in rows.indexed) widget.keyOf(r): i};
    RowMotion? started;
    RowMotion motion() => started ??= _start();
    var coming = 0, going = 0;

    final merged = <ShownRow<R>>[];
    var next = 0;
    void upTo(int index) {
      for (; next <= index; next++) {
        final row = rows[next];
        final old = before[widget.keyOf(row)];
        merged.add(
          old != null && !old.leaving ? (old..row = row) : ShownRow(row, motion: motion(), order: coming++),
        );
      }
    }

    for (final old in shown) {
      final at = now[widget.keyOf(old.row)];
      if (at != null) {
        if (at >= next) upTo(at);
      } else {
        // Gone: shrinks away where it was (or goes on shrinking).
        merged.add(old.leaving ? old : ShownRow(old.row, motion: motion(), leaving: true, order: going++));
      }
    }
    upTo(rows.length - 1);
    return merged;
  }

  RowMotion _start() {
    final motion = RowMotion(this, AnimatedTreeRows.duration);
    _motions.add(motion);
    // Their room is whole: rows gathered as they came are rows again, below what shows.
    void whole() {
      if (motion.opening.value < 1 || !mounted) return;
      motion.opening.removeListener(whole);
      if (_shown.any((s) => s.gathered.isNotEmpty && s.coming && s.motion == motion)) {
        setState(
          () => _shown = [
            for (final s in _shown) ...s.coming ? ungathered([s]) : [s],
          ],
        );
      }
    }

    motion.opening.addListener(whole);
    motion.controller.addStatusListener((status) {
      if (status != AnimationStatus.completed || !mounted) return;
      setState(() {
        _shown = [
          for (final s in _shown)
            if (s.motion != motion) s else if (!s.leaving) s..motion = null,
        ];
      });
      _motions.remove(motion);
      motion.dispose();
    });
    motion.controller.forward();
    return motion;
  }

  void _stopAll() {
    for (final m in _motions) {
      m.dispose();
    }
    _motions.clear();
  }

  @override
  void dispose() {
    _stopAll();
    super.dispose();
  }

  /// Scrolls the row to show into view, a third of the way down (less near the list's ends).
  void _showRow() {
    if (!mounted || _motions.isNotEmpty) return;
    final index = widget.show == null ? null : _indexOf[widget.show];
    if (index == null) return; // Not listed yet (a file just made): when it is.
    final sliver = context.findRenderObject()! as RenderSliver;
    final position = Scrollable.of(context).position;
    if (!position.hasContentDimensions) return;
    final top = sliver.constraints.precedingScrollExtent + widget.extent * index;
    final view = position.viewportDimension;
    // Clear of its folder's row in the band.
    final over = _tree != null && _tree!.parent[index] >= 0 ? widget.extent : 0.0;
    if (top < position.pixels + over || top + widget.extent > position.pixels + view - widget.covered) {
      final target = (top - view / 3).clamp(position.minScrollExtent, position.maxScrollExtent);
      position.jumpTo(target);
    }
    widget.onShown?.call();
  }

  @override
  Widget build(BuildContext context) {
    _indexOf = {for (final (i, s) in _shown.indexed) _keyOf(s): i};
    final tree = _tree = widget.band == null
        ? null
        : RowTree([for (final s in _shown) widget.levelOf!(s.row)]);
    if (widget.show != null) WidgetsBinding.instance.addPostFrameCallback((_) => _showRow());
    // The same through a motion's frames: only the rows' room changes, no row is built again.
    final rows = SliverChildBuilderDelegate(
      _row,
      childCount: _shown.length,
      findChildIndexCallback: (key) => key is ValueKey<Object> ? _indexOf[key.value] : null,
    );
    return ListenableBuilder(
      listenable: Listenable.merge([for (final m in _motions) m.controller]),
      builder: (context, _) {
        final offsets = RowOffsets([for (final s in _shown) s.tall(widget.extent)]);
        final list = SliverRows(delegate: rows, offsets: offsets);
        if (tree == null) return list;
        return StuckFolders(
          list: list,
          tree: tree,
          offsets: offsets,
          extent: widget.extent,
          band: widget.band!,
          side: widget.side,
          rowBuilder: (context, row, line) => KeyedSubtree(
            key: ValueKey(widget.keyOf(_shown[row].row)),
            child: widget.stuckBuilder!(context, _shown[row].row, () => _back(line - offsets[row])),
          ),
        );
      },
    );
  }

  Object _keyOf(ShownRow<R> s) => s.gathered.isEmpty ? widget.keyOf(s.row) : (gathered: widget.keyOf(s.row));

  /// The row itself: the same widget while it looks the same.
  Widget _built(ShownRow<R> s) {
    final look = widget.lookOf?.call(s.row) ?? widget;
    if (s.built == null || s.look != look) {
      s.built = widget.itemBuilder(s.row);
      s.look = look;
    }
    return s.built!;
  }

  /// Where a row's own part of its motion starts.
  double _startOf(ShownRow<R> s) =>
      math.min(s.order, AnimatedTreeRows._staggered) * AnimatedTreeRows._stagger * (s.leaving ? 0.5 : 1);

  /// Scrolls [by] back at once: from the band's row to the folder's own, in the same place.
  void _back(double by) {
    final position = Scrollable.of(context).position;
    position.jumpTo(math.max(position.minScrollExtent, position.pixels - by));
  }

  Widget _row(BuildContext context, int i) {
    final shown = _shown[i];
    if (shown.gathered.isNotEmpty) {
      return SizedBox.shrink(key: ValueKey<Object>(_keyOf(shown)));
    }
    // Every row has the same wrapper, still or moving: a row keeps its state when its
    // motion ends.
    final leaving = shown.leaving;
    return KeyedSubtree(
      key: ValueKey<Object>(widget.keyOf(shown.row)),
      child: IgnorePointer(
        ignoring: leaving,
        // The list gives the row its room; it keeps its height in it, cut at the bottom.
        child: ClipRect(
          child: OverflowBox(
            alignment: AlignmentDirectional.topStart,
            minHeight: widget.extent,
            maxHeight: widget.extent,
            child: MorphEntrance(
              animation: shown.motion?.controller ?? kAlwaysCompleteAnimation,
              leaving: leaving,
              start: _startOf(shown),
              span: leaving ? AnimatedTreeRows._outSpan : AnimatedTreeRows._inSpan,
              scaleFrom: 0.7,
              alignment: Alignment.centerLeft,
              spring: AnimatedTreeRows._spring,
              child: _built(shown),
            ),
          ),
        ),
      ),
    );
  }
}
