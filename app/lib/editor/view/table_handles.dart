import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../design/app_icons.dart';

// The table editor's handles (internal 392–395): a grip on a row's left border and on a
// column's top border (a tap opens its menu, a drag moves it), "+" buttons on the bottom and
// right borders, and the marks drawn over the table (a ring on the caret's cell, a row or column
// picked, where a dragged one lands).

/// Where a laid-out table's rows and columns are, in its own coordinates.
@immutable
final class TableGeometry {
  const TableGeometry(this.rowTops, this.columnLefts);

  /// Each row's top, then the last one's bottom.
  final List<double> rowTops;

  /// Each column's left, then the last one's right.
  final List<double> columnLefts;

  /// The [table]'s, once laid out.
  static TableGeometry? of(RenderTable? table) {
    if (table == null || !table.attached || !table.hasSize || table.debugNeedsLayout) return null;
    if (table.rows == 0 || table.columns == 0) return null;
    final lefts = <double>[];
    for (var x = 0; x < table.columns; x++) {
      final cell = table.column(x).firstOrNull;
      if (cell == null || !cell.hasSize) return null;
      lefts.add((cell.parentData! as BoxParentData).offset.dx);
      if (x == table.columns - 1) lefts.add(lefts.last + cell.size.width);
    }
    return TableGeometry([
      for (var y = 0; y < table.rows; y++) table.getRowBox(y).top,
      table.getRowBox(table.rows - 1).bottom,
    ], lefts);
  }

  int get rows => rowTops.length - 1;
  int get columns => columnLefts.length - 1;
  double get width => columnLefts.last;
  double get height => rowTops.last;

  Rect row(int r) => Rect.fromLTRB(columnLefts.first, rowTops[r], width, rowTops[r + 1]);
  Rect column(int c) => Rect.fromLTRB(columnLefts[c], rowTops.first, columnLefts[c + 1], height);
  Rect cell(int r, int c) => Rect.fromLTRB(columnLefts[c], rowTops[r], columnLefts[c + 1], rowTops[r + 1]);

  /// The row at [y] (the nearest past the edges).
  int rowAt(double y) => _index(rowTops, y);

  /// The column at [x] (the nearest past the edges).
  int columnAt(double x) => _index(columnLefts, x);

  /// Among the lines between [first] and the last ([edges]: rows' tops or columns' lefts),
  /// the one nearest [at]: where a dragged row or column would land.
  static int nearestGap(List<double> edges, double at, {int first = 0}) {
    var best = first;
    for (var g = first; g < edges.length; g++) {
      if ((edges[g] - at).abs() < (edges[best] - at).abs()) best = g;
    }
    return best;
  }

  static int _index(List<double> edges, double at) {
    for (var i = 1; i < edges.length - 1; i++) {
      if (at < edges[i]) return i - 1;
    }
    return edges.length - 2;
  }

  @override
  bool operator ==(Object other) =>
      other is TableGeometry &&
      listEquals(other.rowTops, rowTops) &&
      listEquals(other.columnLefts, columnLefts);

  @override
  int get hashCode => Object.hash(Object.hashAll(rowTops), Object.hashAll(columnLefts));
}

/// A handle on the table's border: a grip (a row's or a column's), a small pill that opens its
/// menu and is dragged, or a round "+" button. Drawn at [mark] in the box laid out for it, which
/// takes the finger ([target]).
class TableHandle extends StatelessWidget {
  /// A [row]'s grip (its pill upright) on the left border, or a column's (lying) on the top one.
  const TableHandle.grip({
    super.key,
    required this.mark,
    required this.onPress,
    required bool row,
    this.lit = false,
    this.onDragStart,
    this.onDragUpdate,
    this.onDragEnd,
    this.onHover,
  }) : vertical = row,
       label = row ? 'Row' : 'Column',
       icon = row ? FLucideIcons.gripVertical : FLucideIcons.gripHorizontal,
       round = false;

  /// A "+" button: a row added at the bottom, a column at the right.
  const TableHandle.add({
    super.key,
    required this.mark,
    required this.onPress,
    required this.label,
    this.onHover,
  }) : icon = AppIcons.add,
       round = true,
       lit = false,
       vertical = false,
       onDragStart = null,
       onDragUpdate = null,
       onDragEnd = null;

  final Rect mark;
  final VoidCallback onPress;
  final String label;
  final IconData icon;
  final bool round;

  /// Drawn as pressed: its row or column is picked or being dragged.
  final bool lit;

  /// Dragged up and down (a row's grip), else sideways.
  final bool vertical;
  final GestureDragStartCallback? onDragStart;
  final GestureDragUpdateCallback? onDragUpdate;
  final VoidCallback? onDragEnd;
  final ValueChanged<bool>? onHover;

  /// How big a grip and a "+" are drawn: a little bigger on a [touch] device.
  static Size gripSize({required bool row, required bool touch}) {
    final (thick, long) = touch ? (14.0, 24.0) : (12.0, 20.0);
    return row ? Size(thick, long) : Size(long, thick);
  }

  static Size addSize({required bool touch}) => Size.square(touch ? 22 : 18);

  /// The target around a handle at [anchor] on the border facing [out] (a unit offset: left, up,
  /// down or right): past the border more than in over the cells' words; a finger's size on a
  /// [touch] device.
  static Rect target(Offset anchor, Offset out, {required bool touch}) {
    final (reach, inward, along) = touch ? (32.0, 12.0, 44.0) : (22.0, 8.0, 36.0);
    final deep = out.dx != 0;
    return Rect.fromCenter(
      center: anchor + out * ((reach - inward) / 2),
      width: deep ? reach + inward : along,
      height: deep ? along : reach + inward,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final tappable = FTappable(
      semanticsLabel: label,
      onPress: onPress,
      onHoverChange: onHover,
      builder: (context, variants, _) {
        final on =
            lit || variants.contains(FTappableVariant.hovered) || variants.contains(FTappableVariant.pressed);
        return Stack(
          children: [
            Positioned.fromRect(
              rect: mark,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: on ? colors.primary : colors.background,
                  border: Border.all(color: on ? colors.primary : colors.border),
                  borderRadius: BorderRadius.circular(round ? mark.shortestSide / 2 : 4),
                ),
                child: Icon(
                  icon,
                  size: mark.shortestSide - (round ? 2 : 6),
                  color: on ? colors.primaryForeground : colors.mutedForeground,
                ),
              ),
            ),
          ],
        );
      },
    );
    final drags = onDragStart != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: drags && vertical ? onDragStart : null,
      onVerticalDragUpdate: drags && vertical ? onDragUpdate : null,
      onVerticalDragEnd: drags && vertical ? (_) => onDragEnd?.call() : null,
      onVerticalDragCancel: drags && vertical ? onDragEnd : null,
      onHorizontalDragStart: drags && !vertical ? onDragStart : null,
      onHorizontalDragUpdate: drags && !vertical ? onDragUpdate : null,
      onHorizontalDragEnd: drags && !vertical ? (_) => onDragEnd?.call() : null,
      onHorizontalDragCancel: drags && !vertical ? onDragEnd : null,
      child: tappable,
    );
  }
}

/// What is marked over the table: the caret's cell, a row or column picked (its menu open, or dragged), and
/// while dragging, where it is and where it would land.
@immutable
final class TableMarks {
  const TableMarks({this.cell, this.pickedRow, this.pickedColumn, this.dropAt, this.dragAt});

  /// The caret's cell (row, column): a ring inside its lines.
  final (int, int)? cell;
  final int? pickedRow, pickedColumn;

  /// The line a dragged row (or column) would land on: a row's top or a column's left, or
  /// the table's end.
  final int? dropAt;

  /// Where the dragged row (or column) is held: y (or x) in the table.
  final double? dragAt;

  @override
  bool operator ==(Object other) =>
      other is TableMarks &&
      other.cell == cell &&
      other.pickedRow == pickedRow &&
      other.pickedColumn == pickedColumn &&
      other.dropAt == dropAt &&
      other.dragAt == dragAt;

  @override
  int get hashCode => Object.hash(cell, pickedRow, pickedColumn, dropAt, dragAt);
}

/// Paints [marks] over a table laid out as [geometry].
final class TableMarksPainter extends CustomPainter {
  const TableMarksPainter(this.geometry, this.marks, this.color, this.corner);

  final TableGeometry? geometry;
  final TableMarks marks;
  final Color color;

  /// The table's corners: the ring in a corner cell follows them.
  final Radius corner;

  @override
  void paint(Canvas canvas, Size size) {
    final g = geometry;
    if (g == null) return;
    final tint = Paint()..color = color.withValues(alpha: 0.08);
    final line = Paint()..color = color;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    if (marks.cell case (final r, final c) when r < g.rows && c < g.columns) {
      Radius at(bool here) => here ? corner : Radius.zero;
      final top = r == 0, bottom = r == g.rows - 1, left = c == 0, right = c == g.columns - 1;
      final ring = RRect.fromRectAndCorners(
        g.cell(r, c),
        topLeft: at(top && left),
        topRight: at(top && right),
        bottomLeft: at(bottom && left),
        bottomRight: at(bottom && right),
      );
      canvas.drawRRect(ring.deflate(1), stroke);
    }
    final row = marks.pickedRow, column = marks.pickedColumn;
    if (row != null && row < g.rows) canvas.drawRect(g.row(row), tint);
    if (column != null && column < g.columns) canvas.drawRect(g.column(column), tint);
    final held = marks.dragAt;
    if (held != null && row != null && row < g.rows) {
      final r = g.row(row);
      final top = (held - r.height / 2).clamp(0.0, g.height - r.height);
      canvas.drawRect(Rect.fromLTWH(r.left, top, r.width, r.height).deflate(1), stroke);
    } else if (held != null && column != null && column < g.columns) {
      final c = g.column(column);
      final left = (held - c.width / 2).clamp(0.0, g.width - c.width);
      canvas.drawRect(Rect.fromLTWH(left, c.top, c.width, c.height).deflate(1), stroke);
    }
    if (marks.dropAt case final at?) {
      if (row != null && at < g.rowTops.length) {
        final y = g.rowTops[at].clamp(1.0, g.height - 1);
        canvas.drawRect(Rect.fromLTRB(0, y - 1, g.width, y + 1), line);
      } else if (column != null && at < g.columnLefts.length) {
        final x = g.columnLefts[at].clamp(1.0, g.width - 1);
        canvas.drawRect(Rect.fromLTRB(x - 1, 0, x + 1, g.height), line);
      }
    }
  }

  @override
  bool shouldRepaint(TableMarksPainter old) =>
      old.geometry != geometry || old.marks != marks || old.color != color || old.corner != corner;
}
