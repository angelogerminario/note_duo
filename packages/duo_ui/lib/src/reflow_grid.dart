import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// How a [ReflowGrid] places its children.
enum ReflowMode {
  /// Columns, each child in the shortest one, as tall as it wants.
  masonry,

  /// Rows of equal cells, each as tall as the tallest child.
  grid,
}

/// Where the children of a [ReflowGrid] go: their top-left corners and the height they take.
typedef ReflowPlaces = ({List<Offset> offsets, double height});

/// How many columns of at least [minWidth] fit in [width] with [gap] between them (one at least).
int reflowColumns(double width, double minWidth, double gap) =>
    math.max(1, ((width + gap) / (minWidth + gap)).floor());

/// A masonry of children [heights] tall in [columns] columns [columnWidth] wide: each, in
/// order, in the shortest column so far (the first of equal ones), or in the one [kept] for it,
/// [gap] around them.
ReflowPlaces masonryPlaces(
  List<double> heights, {
  required int columns,
  required double columnWidth,
  required double gap,
  List<int>? kept,
}) {
  final bottoms = List<double>.filled(columns, 0);
  final offsets = <Offset>[];
  for (final (i, h) in heights.indexed) {
    var column = kept?[i] ?? 0;
    for (var c = 1; kept == null && c < columns; c++) {
      if (bottoms[c] < bottoms[column] - 0.5) column = c;
    }
    final top = bottoms[column] == 0 ? 0.0 : bottoms[column] + gap;
    offsets.add(Offset(column * (columnWidth + gap), top));
    bottoms[column] = top + h;
  }
  return (offsets: offsets, height: bottoms.fold(0.0, math.max));
}

/// A grid of [count] cells [cellHeight] tall in [columns] columns [columnWidth] wide, row by row.
ReflowPlaces gridPlaces(
  int count, {
  required int columns,
  required double columnWidth,
  required double cellHeight,
  required double gap,
}) {
  final rows = (count / columns).ceil();
  return (
    offsets: [
      for (var i = 0; i < count; i++)
        Offset((i % columns) * (columnWidth + gap), (i ~/ columns) * (cellHeight + gap)),
    ],
    height: rows == 0 ? 0 : rows * cellHeight + (rows - 1) * gap,
  );
}

/// [children] in a masonry or a grid ([mode]) of columns at least [minColumnWidth] wide. Give each
/// child a key, so it keeps its state when it moves. While its width changes with the same number of
/// columns, a masonry's children keep their columns: none hops as another gets a line taller.
class ReflowGrid extends StatelessWidget {
  const ReflowGrid({
    super.key,
    required this.mode,
    required this.minColumnWidth,
    required this.gap,
    required this.children,
  });

  final ReflowMode mode;
  final double minColumnWidth;
  final double gap;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => _ReflowBody(
    mode: mode,
    minColumnWidth: minColumnWidth,
    gap: gap,
    // Each child its own semantics node: under a route pushed over it (Settings on a phone),
    // Flutter's semantics left a card's geometry unset and threw (a null check in
    // `_buildSemanticsSubtree`). Keyed as the child, so a child keeps its state when the
    // order changes.
    children: [
      for (final child in children)
        Semantics(key: child.key == null ? null : ValueKey<Key>(child.key!), container: true, child: child),
    ],
  );
}

class _ReflowBody extends MultiChildRenderObjectWidget {
  const _ReflowBody({
    required this.mode,
    required this.minColumnWidth,
    required this.gap,
    required super.children,
  });

  final ReflowMode mode;
  final double minColumnWidth, gap;

  @override
  RenderReflowGrid createRenderObject(BuildContext context) =>
      RenderReflowGrid(mode: mode, minColumnWidth: minColumnWidth, gap: gap);

  @override
  void updateRenderObject(BuildContext context, RenderReflowGrid renderObject) => renderObject
    ..mode = mode
    ..minColumnWidth = minColumnWidth
    ..gap = gap;
}

/// A child's place in a [RenderReflowGrid].
class ReflowParentData extends ContainerBoxParentData<RenderBox> {}

/// [ReflowGrid]'s layout: places from [masonryPlaces] or [gridPlaces].
class RenderReflowGrid extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, ReflowParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, ReflowParentData> {
  RenderReflowGrid({required ReflowMode mode, required double minColumnWidth, required double gap})
    : _mode = mode,
      _minColumnWidth = minColumnWidth,
      _gap = gap;

  ReflowMode _mode;
  set mode(ReflowMode value) {
    if (value == _mode) return;
    _mode = value;
    markNeedsLayout();
  }

  double _minColumnWidth;
  set minColumnWidth(double value) {
    if (value == _minColumnWidth) return;
    _minColumnWidth = value;
    markNeedsLayout();
  }

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! ReflowParentData) child.parentData = ReflowParentData();
  }

  Iterable<RenderBox> get _children sync* {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      yield child;
    }
  }

  /// The columns' count and width in [width].
  (int, double) _columns(double width) {
    final columns = reflowColumns(width, _minColumnWidth, _gap);
    return (columns, math.max(0.0, (width - (columns - 1) * _gap) / columns));
  }

  /// The places of children [heights] tall (as each wants to be) in [width], and the grid's
  /// cell height.
  (ReflowPlaces, double) _places(List<double> heights, double width, [List<int>? kept]) {
    final (columns, columnWidth) = _columns(width);
    return switch (_mode) {
      ReflowMode.masonry => (
        masonryPlaces(heights, columns: columns, columnWidth: columnWidth, gap: _gap, kept: kept),
        0.0,
      ),
      ReflowMode.grid => () {
        final cell = heights.fold(0.0, math.max);
        return (
          gridPlaces(heights.length, columns: columns, columnWidth: columnWidth, cellHeight: cell, gap: _gap),
          cell,
        );
      }(),
    };
  }

  /// The masonry last laid out: its children, their heights and columns, how many columns.
  ({double width, int columns, List<RenderBox> children, List<double> heights, List<int> places})? _last;

  /// The columns [children] keep in [width]: the last ones, unless how many there are, the children,
  /// or (at one width) their heights changed.
  List<int>? _kept(List<RenderBox> children, List<double> heights, double width) {
    final last = _last;
    if (_mode != ReflowMode.masonry || last == null) return null;
    final same =
        last.columns == _columns(width).$1 &&
        listEquals(last.children, children) &&
        (last.width != width || listEquals(last.heights, heights));
    return same ? last.places : null;
  }

  /// The width of the last layout with a bounded one.
  double? _lastWidth;

  /// The width to lay out in: an unbounded one (leaving in a switcher's stack) keeps the last.
  double _widthIn(BoxConstraints constraints) => constraints.hasBoundedWidth
      ? constraints.maxWidth
      : math.max(constraints.minWidth, _lastWidth ?? _minColumnWidth);

  @override
  void performLayout() {
    final width = _widthIn(constraints);
    if (constraints.hasBoundedWidth) _lastWidth = width;
    final (columns, columnWidth) = _columns(width);
    final loose = BoxConstraints(minWidth: columnWidth, maxWidth: columnWidth);
    final children = _children.toList();
    final heights = [for (final child in children) (child..layout(loose, parentUsesSize: true)).size.height];
    final (places, cell) = _places(heights, width, _kept(children, heights, width));
    _last = (
      width: width,
      columns: columns,
      children: children,
      heights: heights,
      places: [for (final at in places.offsets) (at.dx / (columnWidth + _gap)).round()],
    );
    if (_mode == ReflowMode.grid) {
      for (final child in children) {
        child.layout(BoxConstraints.tightFor(width: columnWidth, height: cell), parentUsesSize: true);
      }
    }
    for (final (i, child) in children.indexed) {
      (child.parentData! as ReflowParentData).offset = places.offsets[i];
    }
    size = constraints.constrain(Size(width, places.height));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final width = _widthIn(constraints);
    final (_, columnWidth) = _columns(width);
    final loose = BoxConstraints(minWidth: columnWidth, maxWidth: columnWidth);
    final children = _children.toList();
    final heights = [for (final child in children) child.getDryLayout(loose).height];
    final (places, _) = _places(heights, width, _kept(children, heights, width));
    return constraints.constrain(Size(width, places.height));
  }

  @override
  double computeMinIntrinsicWidth(double height) => _minColumnWidth;

  @override
  double computeMaxIntrinsicWidth(double height) => _minColumnWidth;

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
