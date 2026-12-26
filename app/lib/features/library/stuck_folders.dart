import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'tree_rows.dart';

/// Which rows of a tree's list are inside which, from their levels (a row is inside the last one
/// above it that is less deep).
class RowTree {
  RowTree(List<int> levels)
    : parent = List.filled(levels.length, -1),
      after = List.filled(levels.length, levels.length) {
    final open = <int>[];
    for (final (i, level) in levels.indexed) {
      while (open.isNotEmpty && levels[open.last] >= level) {
        after[open.removeLast()] = i;
      }
      if (open.isNotEmpty) parent[i] = open.last;
      open.add(i);
    }
  }

  /// The folder's row each row is in, -1 at the top level.
  final List<int> parent;

  /// The first row after each row and all that is inside it.
  final List<int> after;

  /// Whether rows show inside row [index].
  bool holds(int index) => after[index] > index + 1;
}

/// A folder's row kept in view: its place in the list and the `top` it is drawn at, in the list's own offsets.
typedef StuckRow = ({int row, double top});

/// The folders' rows to keep at [line] (the list's offset at the top of what shows): the innermost
/// open folder the line is in. The next open folder's row pushes it up as it comes, and so does
/// its own end, which uncovers the folder around it (drawn first, under it). None while the
/// folder's own row is still there.
List<StuckRow> stuckFolders(RowTree tree, RowOffsets rows, double line, double height) {
  const hair = 0.01;
  if (rows.length == 0 || line <= 0 || line >= rows.end) return const [];
  final at = rows.rowAt(line + hair);
  if (tree.holds(at) && (rows[at] - line).abs() <= hair) return const [];
  final folder = tree.holds(at) ? at : tree.parent[at];
  if (folder < 0) return const [];
  var push = double.infinity;
  for (var i = at + 1; i < rows.length && rows[i] < line + height; i++) {
    if (tree.holds(i)) {
      push = rows[i] - height;
      break;
    }
  }
  double top(int row) => math.min(math.min(line, push), rows[tree.after[row]] - height);
  bool shows(double top) => top > line - height + hair;

  final own = top(folder);
  var around = tree.parent[folder];
  while (around >= 0 && tree.after[around] == tree.after[folder]) {
    around = tree.parent[around];
  }
  return [
    if (around >= 0 && own < line && top(around) > own) (row: around, top: top(around)),
    if (shows(own)) (row: folder, top: own),
  ];
}

/// How a list keeps an open folder's row at the scroll view's top: on [color].
class StuckBand {
  const StuckBand({required this.color});

  final Color color;
}

/// [list], the rows of a tree at [offsets], with the row of the folder scrolled into kept over it
/// ([stuckFolders]) in [band], which runs [side] past the rows' sides. [rowBuilder] makes a folder's row
/// there; its `line` is the offset it stands at, for a press that goes back to the row itself.
class StuckFolders extends StatelessWidget {
  const StuckFolders({
    super.key,
    required this.list,
    required this.tree,
    required this.offsets,
    required this.extent,
    required this.band,
    required this.side,
    required this.rowBuilder,
  });

  final Widget list;
  final RowTree tree;
  final RowOffsets offsets;
  final double extent;
  final StuckBand band;
  final double side;
  final Widget Function(BuildContext context, int row, double line) rowBuilder;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final line = constraints.scrollOffset - _startOf(constraints);
      final stuck = stuckFolders(tree, offsets, line, extent);
      return _Banded(
        side: side,
        list: list,
        band: stuck.isEmpty ? null : _Band(stuck: stuck, line: line, of: this),
      );
    },
  );
}

/// How far below the scroll view's top the sliver starts to show (0 once it is scrolled into).
double _startOf(SliverConstraints constraints) =>
    math.max(0, constraints.viewportMainAxisExtent - constraints.remainingPaintExtent);

class _Band extends StatelessWidget {
  const _Band({required this.stuck, required this.line, required this.of});

  final List<StuckRow> stuck;
  final double line;
  final StuckFolders of;

  @override
  Widget build(BuildContext context) {
    final bottom = stuck.map((s) => s.top - line + of.extent).reduce(math.max);
    return SizedBox(
      key: const Key('stuck-folder'),
      height: bottom,
      child: ClipRect(
        child: Stack(
          children: [
            for (final (:row, top: at) in stuck)
              Positioned(
                key: ValueKey(row),
                top: at - line,
                left: 0,
                right: 0,
                height: of.extent,
                child: ColoredBox(
                  color: of.band.color,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: of.side),
                    child: of.rowBuilder(context, row, line),
                  ),
                ),
              ),
            const Positioned(left: 0, right: 0, bottom: 0, child: IgnorePointer(child: Rule())),
          ],
        ),
      ),
    );
  }
}

enum _Part { list, band }

/// A sliver [list] with a box [band] over it at the scroll view's top, [side] wider at each side.
class _Banded extends SlottedMultiChildRenderObjectWidget<_Part, RenderObject> {
  const _Banded({required this.list, required this.band, required this.side});

  final Widget list;
  final Widget? band;
  final double side;

  @override
  Iterable<_Part> get slots => _Part.values;

  @override
  Widget? childForSlot(_Part slot) => switch (slot) {
    _Part.list => list,
    _Part.band => band,
  };

  @override
  _RenderBanded createRenderObject(BuildContext context) => _RenderBanded(side);

  @override
  void updateRenderObject(BuildContext context, _RenderBanded renderObject) => renderObject.side = side;
}

class _RenderBanded extends RenderSliver
    with SlottedContainerRenderObjectMixin<_Part, RenderObject>, RenderSliverHelpers {
  _RenderBanded(this._side);

  double _side;
  set side(double value) {
    if (value == _side) return;
    _side = value;
    markNeedsLayout();
  }

  RenderSliver get _list => childForSlot(_Part.list)! as RenderSliver;
  RenderBox? get _band => childForSlot(_Part.band) as RenderBox?;

  /// From where the sliver shows to where the band is.
  Offset get _bandAt => Offset(-_side, -_startOf(constraints));

  @override
  void performLayout() {
    _list.layout(constraints, parentUsesSize: true);
    geometry = _list.geometry;
    _band?.layout(BoxConstraints.tightFor(width: constraints.crossAxisExtent + 2 * _side));
  }

  // The list first, the band over it (none yet as they are put in).
  @override
  Iterable<RenderObject> get children => [?childForSlot(_Part.list), ?childForSlot(_Part.band)];

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!geometry!.visible) return;
    context.paintChild(_list, offset);
    if (_band case final band?) context.paintChild(band, offset + _bandAt);
  }

  @override
  bool hitTestChildren(
    SliverHitTestResult result, {
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) {
    if (_band case final band? when mainAxisPosition - _bandAt.dy < band.size.height) {
      hitTestBoxChild(
        BoxHitTestResult.wrap(result),
        band,
        mainAxisPosition: mainAxisPosition,
        crossAxisPosition: crossAxisPosition,
      );
      return true; // Nothing under it.
    }
    return _list.hitTest(result, mainAxisPosition: mainAxisPosition, crossAxisPosition: crossAxisPosition);
  }

  @override
  double childMainAxisPosition(RenderObject child) => child == _list ? 0 : _bandAt.dy;

  @override
  double childCrossAxisPosition(RenderObject child) => child == _list ? 0 : _bandAt.dx;

  @override
  double childScrollOffset(RenderObject child) => child == _list ? 0 : constraints.scrollOffset + _bandAt.dy;

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    if (child != _list) transform.translateByDouble(_bandAt.dx, _bandAt.dy, 0, 1);
  }
}
