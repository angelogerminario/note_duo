import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'table_bar.dart';
import 'table_handles.dart';
import 'table_menu.dart';
import 'table_view.dart';

typedef _Drag = ({bool row, int from, double? at, int? gap});

/// A grid table's handles (internal 394–395): grips on the row's left border and the column's
/// top border of the cell under the pointer (else the caret's), a tap opening its menu and a
/// drag moving it; "+" buttons on the bottom and right borders adding a row or a column; and in a
/// wide window the table's bar while the caret is in it ([TableBar]; a phone has those buttons in
/// its toolbar). They float over the note, following the table as it scrolls, kept in its part in
/// view when it is wider than the note.
mixin TableGrips on State<TableView> implements TableCommands {
  final gridKey = GlobalKey();

  /// A table wider than the note scrolls sideways by it (`TableScroll`).
  final sideways = ScrollController();
  final _link = LayerLink();
  final _portal = OverlayPortalController();
  TableGeometry? _geometry;

  /// The cell under the pointer, and whether it is over the table or one of its handles.
  (int, int)? _hover;
  bool _pointerIn = false, _onHandle = false;

  /// The row (in the table, the header 0) or column whose menu is open.
  int? _pickedRow, _pickedColumn;
  _Drag? _drag;

  /// How far the handles reach out of the table (their overlay's margin).
  static const _margin = 52.0;

  /// What the table's bar offers, with the caret in the table.
  List<TableTool> get tools;

  /// The box holding the grid, as wide as what is in view.
  RenderBox? get frame;

  /// Call from initState.
  void attachGrips() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _portal.show();
  });

  @override
  void dispose() {
    sideways.dispose();
    super.dispose();
  }

  /// The part of the grid in view sideways, its x from its left: all of it unless it scrolls.
  ({double start, double end}) _inView(TableGeometry g) {
    if (!sideways.hasClients || !sideways.position.hasContentDimensions) return (start: 0, end: g.width);
    final p = sideways.position;
    return (
      start: p.pixels.clamp(0, g.width).toDouble(),
      end: (p.pixels + p.viewportDimension).clamp(0, g.width).toDouble(),
    );
  }

  /// The page the table scrolls in.
  ScrollableState? get _page => Scrollable.maybeOf(context, axis: Axis.vertical);

  RenderTable? get grid {
    final grid = gridKey.currentContext?.findRenderObject();
    return grid is RenderTable && grid.attached && grid.hasSize ? grid : null;
  }

  /// The table's rows and columns as laid out now.
  TableGeometry? get geometry => TableGeometry.of(grid);

  /// Call from build: the handles follow the table's layout after it.
  void measureAfterLayout() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    final g = geometry;
    if (g != _geometry) setState(() => _geometry = g);
  });

  /// [grid] with the pointer followed, the marks painted over it, and the handles.
  Widget withGrips(Widget grid, Color color, Radius corner) {
    grid = CustomPaint(foregroundPainter: TableMarksPainter(_geometry, _marks, color, corner), child: grid);
    if (widget.host == null) return grid;
    return MouseRegion(
      onEnter: (_) => setState(() => _pointerIn = true),
      onHover: _hovered,
      onExit: (_) => setState(() => _pointerIn = false),
      child: CompositedTransformTarget(link: _link, child: grid),
    );
  }

  /// [view] with the handles' overlay.
  Widget withHandles(Widget view) => widget.host == null
      ? view
      : OverlayPortal(
          controller: _portal,
          overlayChildBuilder: (context) =>
              ListenableBuilder(listenable: sideways, builder: (context, _) => _handles(context)),
          child: view,
        );

  void _hovered(PointerHoverEvent event) {
    final g = _geometry;
    if (g == null) return;
    final at = (g.rowAt(event.localPosition.dy), g.columnAt(event.localPosition.dx));
    if (at != _hover || !_pointerIn) {
      setState(() {
        _hover = at;
        _pointerIn = true;
      });
    }
  }

  /// Cell ([row], [column])'s menu at [global], after [first].
  void cellMenu(int row, int column, Rect global, {List<FItemGroupMixin> first = const []}) =>
      showContextMenuBy(context, global, [...first, ...tableCellMenu(widget.table.edits, row, column, this)]);

  /// Row [row]'s (data rows from 1) or column [column]'s grip menu, by its grip.
  Future<void> _gripMenu({int? row, int? column}) async {
    final g = _geometry, box = grid;
    if (g == null || box == null) return;
    final at = row != null
        ? Offset(0, (g.rowTops[row] + g.rowTops[row + 1]) / 2)
        : Offset((g.columnLefts[column!] + g.columnLefts[column + 1]) / 2, 0);
    setState(() {
      _pickedRow = row;
      _pickedColumn = column;
    });
    final table = widget.table.edits;
    final menu = row != null ? tableRowMenu(table, row - 1, this) : tableColumnMenu(table, column!, this);
    await showContextMenu(context, box.localToGlobal(at), menu);
    if (mounted) {
      setState(() {
        _pickedRow = null;
        _pickedColumn = null;
      });
    }
  }

  void _dragStart({required bool row, required int from}) =>
      setState(() => _drag = (row: row, from: from, at: null, gap: null));

  void _dragUpdate(Offset global) {
    final g = _geometry, box = grid, d = _drag;
    if (g == null || box == null || d == null) return;
    final local = box.globalToLocal(global);
    final at = d.row ? local.dy : local.dx;
    // Rows land between data rows (the header stays first); columns anywhere.
    final gap = d.row
        ? TableGeometry.nearestGap(g.rowTops, at, first: 1)
        : TableGeometry.nearestGap(g.columnLefts, at);
    setState(() => _drag = (row: d.row, from: d.from, at: at, gap: gap));
  }

  void _dragEnd() {
    final d = _drag;
    setState(() => _drag = null);
    final to = d == null ? null : _dropIndex(d);
    if (d == null || to == null || to == d.from) return;
    d.row ? moveRow(d.from, to) : moveColumn(d.from, to);
  }

  /// Where a drag at [d] puts its row (among the data rows) or column.
  static int? _dropIndex(_Drag d) {
    final gap = d.gap;
    if (gap == null) return null;
    final g = d.row ? gap - 1 : gap;
    return g > d.from ? g - 1 : g;
  }

  TableMarks get _marks {
    final d = _drag;
    if (d == null) return TableMarks(cell: headCell, pickedRow: _pickedRow, pickedColumn: _pickedColumn);
    final to = _dropIndex(d);
    return TableMarks(
      pickedRow: d.row ? d.from + 1 : null,
      pickedColumn: d.row ? null : d.from,
      dropAt: to == null || to == d.from ? null : d.gap,
      dragAt: d.at,
    );
  }

  Widget _handles(BuildContext context) {
    final g = _geometry;
    if (g == null || widget.host == null) return const SizedBox.shrink();
    final d = _drag;
    final picked = _pickedRow != null || _pickedColumn != null;
    final under = (_pointerIn || _onHandle) ? _hover : null;
    final at = under ?? headCell;
    final row = d != null ? (d.row ? d.from + 1 : null) : (picked ? _pickedRow : at?.$1);
    final column = d != null ? (d.row ? null : d.from) : (picked ? _pickedColumn : at?.$2);
    final rows = widget.table.table.rows.length, columns = widget.table.table.columns;
    final v = _inView(g);
    double inView(double x) => x.clamp(v.start, v.end);
    const m = Offset(_margin, _margin);
    final touch = context.isTouch, wide = !ShellMetrics.isCompact(MediaQuery.sizeOf(context).width);
    void hover(bool on) => setState(() => _onHandle = on);
    // Each handle in a slot of its own: one coming or going (the row grip while a column is
    // dragged) never rebuilds another, which would end its drag.
    Widget place(String slot, Offset anchor, Offset out, Size size, Widget Function(Rect mark) handle) {
      final target = TableHandle.target(anchor, out, touch: touch);
      return Positioned.fromRect(
        key: ValueKey(('table-handle-slot', slot)),
        rect: target.shift(m),
        child: handle(
          Rect.fromCenter(center: anchor - target.topLeft, width: size.width, height: size.height),
        ),
      );
    }

    Widget grip(int index, {required bool row}) {
      final at = d?.at;
      return place(
        row ? 'row' : 'column',
        row
            ? Offset(v.start, at?.clamp(0, g.height) ?? (g.rowTops[index] + g.rowTops[index + 1]) / 2)
            : Offset(inView(at ?? (g.columnLefts[index] + g.columnLefts[index + 1]) / 2), 0),
        row ? const Offset(-1, 0) : const Offset(0, -1),
        TableHandle.gripSize(row: row, touch: touch),
        (mark) => TableHandle.grip(
          key: ValueKey(row ? 'table-row-grip' : 'table-column-grip'),
          mark: mark,
          row: row,
          lit: d != null || picked,
          onPress: () => row ? _gripMenu(row: index) : _gripMenu(column: index),
          onDragStart: (_) => _dragStart(row: row, from: row ? index - 1 : index),
          onDragUpdate: (u) => _dragUpdate(u.globalPosition),
          onDragEnd: _dragEnd,
          onHover: hover,
        ),
      );
    }

    final addSize = TableHandle.addSize(touch: touch);
    return Stack(
      children: [
        // As big as the grid and its margin, not as the overlay: laid out from the grid's corner, the
        // overlay's size ended at the table's right border on a phone, half of its + cut off.
        Positioned(
          left: 0,
          top: 0,
          width: g.width + 2 * _margin,
          height: g.height + 2 * _margin,
          child: CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            offset: -m,
            child: Stack(
              children: [
                if (row != null && row >= 1 && row < g.rowTops.length - 1) grip(row, row: true),
                if (column != null && column < g.columns) grip(column, row: false),
                if (at != null && d == null && !picked) ...[
                  place(
                    'add-row',
                    Offset((v.start + v.end) / 2, g.height),
                    const Offset(0, 1),
                    addSize,
                    (mark) => TableHandle.add(
                      key: const ValueKey('table-add-row'),
                      label: 'Add Row',
                      mark: mark,
                      onPress: () => change((t) => t.insertRow(t.table.rows.length), then: (rows + 1, at.$2)),
                      onHover: hover,
                    ),
                  ),
                  place(
                    'add-column',
                    Offset(v.end, (g.rowTops[0] + g.rowTops[1]) / 2),
                    const Offset(1, 0),
                    addSize,
                    (mark) => TableHandle.add(
                      key: const ValueKey('table-add-column'),
                      label: 'Add Column',
                      mark: mark,
                      onPress: () => change((t) => t.insertColumn(t.table.columns), then: (at.$1, columns)),
                      onHover: hover,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (wide)
          TableBar(
            visible: headCell != null && d == null && TickerMode.valuesOf(this.context).enabled,
            tools: headCell == null ? const [] : tools,
            table: () => frame,
            page: () => switch (_page?.context.findRenderObject()) {
              final RenderBox box when box.attached && box.hasSize => box,
              _ => null,
            },
            // The caret's blinking too: a pane beside the note may move it without a scroll.
            moves: Listenable.merge([?_page?.position, widget.caretVisible]),
          ),
      ],
    );
  }
}
