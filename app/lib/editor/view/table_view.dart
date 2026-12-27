import 'package:duo_ui/duo_ui.dart' show FBuildContext, FItemGroupMixin;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../model/editor_link.dart';
import 'block_display.dart';
import 'caret_layer.dart';
import 'editor_styles.dart';
import 'inline_display.dart' show MissingLink;
import 'link_hits.dart';
import 'table_bar.dart';
import 'table_cells.dart';
import 'table_grips.dart';
import 'table_menu.dart';
import 'table_scroll.dart';

/// What a grid table needs from the editor.
abstract interface class TableHost {
  /// Applies [edits] (ranges in the table block's source) to the note; with [caret], the
  /// caret then goes where it says in the table after them (an offset in its source), the
  /// editor focused.
  void editTable(List<TextEdit> edits, {int? Function(TableText after)? caret});

  /// Shows the table's Markdown with the caret at [offset] in the block's source.
  void editTableSource(int offset);

  /// The chart button (internal 1119): the table made a chart, or its chart drawn again.
  void chart();
}

/// A pipe table drawn as a grid whose cells are the note's own text (internal EDITOR §6):
/// a card in forui's colours, the header on the muted colour, lines between the rows
/// and the columns, each cell's inline Markdown drawn and wrapping. The note's caret goes
/// through the cells (the editor's motion and painters: no field of its own); the caret's cell
/// shows its markers dimmed, as the caret's line does. With a [host], grips, "+" buttons, its
/// bar ([TableGrips]) and the cells' menu change rows and columns, each change a slice of the
/// source ([TableEdits]).
class TableView extends StatefulWidget {
  const TableView({
    super.key,
    required this.table,
    required this.styles,
    this.host,
    this.chartable = false,
    this.charted = false,
    this.head,
    this.selection,
    this.composing,
    this.found,
    this.caretVisible = const AlwaysStoppedAnimation(true),
    this.refs,
    this.footnotes,
    this.missing,
  });

  final TableText table;
  final EditorStyles styles;

  /// Null when the note can't be edited: the table is only shown.
  final TableHost? host;

  /// Whether the table's bar has the chart button: the table can be made a chart
  /// ([chartable]) or is one ([charted], the button lit).
  final bool chartable, charted;

  /// The selection's head in the block's source, while the editor has the focus and it is in
  /// the table: its cell shows its markers, its row and column their grips.
  final int? head;

  /// The selection and the IME's composing range, in the block's source.
  final SourceRange? selection, composing;

  /// The page's find's matches in the block (its source's offsets).
  final BlockFound? found;
  final ValueListenable<bool> caretVisible;

  /// The note's link reference definitions, for its cells' `[text][label]`; null: none.
  final LinkRefs? refs;
  final Footnotes? footnotes;

  /// Whether a link's note isn't there yet.
  final MissingLink? missing;

  @override
  State<TableView> createState() => TableViewState();
}

class TableViewState extends State<TableView> with TableGrips {
  final _lines = <(int, int), TableCellLine>{};
  final _frameKey = GlobalKey();
  final _fit = TableFit();

  @override
  TableText get table => widget.table;
  String get _source => table.edits.block.source;

  @override
  void initState() {
    super.initState();
    attachGrips();
  }

  @override
  void didUpdateWidget(TableView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget, found = widget.found, was = old.found;
    final match = found != null && found.current >= 0 && (was == null || found.current != was.current);
    if (match || (widget.head != null && widget.head != old.head)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _keepInView(match: match));
    }
  }

  /// A wide table ([TableScroll]) scrolls sideways to the selection's head when it moves (the
  /// find's current match when that moves), as the note scrolls to keep the caret on the page.
  void _keepInView({required bool match}) {
    final frame = this.frame;
    if (!mounted || !sideways.hasClients || frame == null) return;
    final p = sideways.position, found = widget.found;
    final at = match && found != null && found.current >= 0 ? found.ranges[found.current].from : widget.head;
    final rect = at == null || p.maxScrollExtent <= 0 ? null : caretRect(at);
    if (rect == null) return;
    final view = MatrixUtils.transformRect(frame.getTransformTo(null), Offset.zero & frame.size);
    final margin = widget.styles.gap * 2;
    final by = rect.left < view.left + margin
        ? rect.left - view.left - margin
        : (rect.right > view.right - margin ? rect.right - view.right + margin : 0.0);
    if (by != 0) sideways.jumpTo((p.pixels + by).clamp(p.minScrollExtent, p.maxScrollExtent));
  }

  @override
  RenderBox? get frame {
    final frame = _frameKey.currentContext?.findRenderObject();
    return frame is RenderBox && frame.attached && frame.hasSize ? frame : null;
  }

  @override
  List<TableTool> get tools => tableToolsOf(
    table,
    headCell!,
    () => mounted ? this : null,
    chartable: widget.chartable,
    charted: widget.charted,
  );

  @override
  void chart() => widget.host?.chart();

  @override
  (int, int)? get headCell => switch (widget.head) {
    final head? => switch (table.cellAt(head)) {
      final c? => (c.row, c.column),
      null => null,
    },
    null => null,
  };

  TableCellLine _line(PipeTableCell c) => _lines.putIfAbsent((c.row, c.column), TableCellLine.new);

  // MARK: Where things are

  /// The cell under [global] (the nearest past the edges).
  PipeTableCell? cellUnder(Offset global) {
    final box = grid, g = geometry;
    if (box == null || g == null) return null;
    final local = box.globalToLocal(global);
    final row = table.row(g.rowAt(local.dy).clamp(0, table.rowCount - 1));
    final column = g.columnAt(local.dx);
    if (row.isEmpty) return null;
    return column < row.length ? row[column] : row.last;
  }

  /// The offset in the block's source under [global]: the nearest place in the text of the
  /// cell under it.
  int offsetAt(Offset global) {
    final c = cellUnder(global);
    if (c == null) return table.cells.first.text.start;
    return c.text.start + (_line(c).offsetAt(global, c.text.length) ?? c.text.length);
  }

  /// The global caret rect of [offset] (the block's source) in its cell.
  Rect? caretRect(int offset) {
    final c = table.cellAt(offset) ?? table.cellAt(table.snap(offset));
    if (c == null) return null;
    return _line(c).caretRect((offset - c.text.start).clamp(0, c.text.length));
  }

  /// Where the page draws the caret at [offset] (the block's source), [width] wide ([CaretLayer]).
  CaretPlace? caretPlace(int offset, {required double width}) {
    final c = table.cellAt(offset) ?? table.cellAt(table.snap(offset));
    if (c == null) return null;
    return caretPlaceIn(_line(c), (offset - c.text.start).clamp(0, c.text.length), width: width, clip: frame);
  }

  /// The ends of the line [offset] (the block's source) is on in its cell, as laid out.
  (int, int)? laidLine(int offset) {
    final c = table.cellAt(offset);
    final line = c == null ? null : _line(c).laidLine(offset - c.text.start, c.text.length);
    return line == null ? null : (c!.text.start + line.$1, c.text.start + line.$2);
  }

  /// The table's rect on the screen.
  Rect? get bounds {
    final box = grid;
    return box == null ? null : MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
  }

  /// The link drawn under [global] (in the block's source), or null.
  EditorLink? linkAt(Offset global) {
    final c = cellUnder(global);
    return c == null ? null : linkInLine(_line(c), global)?.shifted(c.text.start);
  }

  EditorLink? _hovered;

  /// The mouse is on [link] (in the block's source), or on none.
  void hover(EditorLink? link) => setState(() => _hovered = link);

  /// Where ↑ or ↓ ([forward]) takes the caret at [offset] with the goal [x] (global): the
  /// line above or below in its cell, else the cell above or below; null past the first or
  /// last row (out of the table).
  int? verticalStep(int offset, double x, bool forward) {
    final c = table.cellAt(offset);
    final rect = caretRect(offset);
    if (c == null || rect == null) return null;
    final line = _line(c), box = line.bounds;
    final y = forward ? rect.bottom + 1 : rect.top - 1;
    if (box != null && y > box.top && y < box.bottom) {
      final at = line.offsetAt(Offset(x, y), c.text.length);
      if (at != null && at != offset - c.text.start) return c.text.start + at;
    }
    final row = c.row + (forward ? 1 : -1);
    if (row < 0 || row >= table.rowCount || table.row(row).isEmpty) return null;
    final cells = table.row(row);
    final next = c.column < cells.length ? cells[c.column] : cells.last;
    final to = _line(next), bounds = to.bounds;
    if (bounds == null) return forward ? next.text.start : next.text.end;
    final at = to.offsetAt(Offset(x, forward ? bounds.top + 1 : bounds.bottom - 1), next.text.length);
    return next.text.start + (at ?? 0);
  }

  /// The menu of the cell holding [offset] (the caret, in the block's source) by [global]
  /// (a right click's point, or the caret's line for the edit menu's "Table…").
  void showCellMenu(Rect global, int offset, {List<FItemGroupMixin> first = const []}) {
    final c = table.cellAt(table.snap(offset));
    if (c != null && widget.host != null) cellMenu(c.row, c.column, global, first: first);
  }

  // MARK: TableCommands

  @override
  void change(List<TextEdit> Function(TableEdits t) edit, {(int, int)? then}) {
    final edits = edit(table.edits);
    if (edits.isEmpty && then == null) return;
    widget.host?.editTable(
      edits,
      caret: then == null
          ? null
          : (t) {
              final r = t.row(then.$1.clamp(0, t.rowCount - 1));
              return r.isEmpty ? null : (then.$2 < r.length ? r[then.$2] : r.last).text.end;
            },
    );
  }

  @override
  void moveRow(int from, int to) {
    final edits = table.edits.moveRow(from, to);
    final at = _caretPlace();
    if (edits.isEmpty) return;
    widget.host?.editTable(
      edits,
      caret: at == null || at.row == 0
          ? null
          : (t) => _place(t, moved(at.row - 1, from, to) + 1, at.column, at.at),
    );
  }

  @override
  void moveColumn(int from, int to) {
    final edits = table.edits.moveColumn(from, to);
    final at = _caretPlace();
    if (edits.isEmpty) return;
    widget.host?.editTable(
      edits,
      caret: at == null ? null : (t) => _place(t, at.row, moved(at.column, from, to), at.at),
    );
  }

  @override
  void editSource(int row, int column) {
    final r = table.row(row.clamp(0, table.rowCount - 1));
    if (r.isEmpty) return;
    widget.host?.editTableSource((column < r.length ? r[column] : r.last).text.end);
  }

  /// The caret's cell and where it is in its text, to follow a row or a column moved.
  ({int row, int column, int at})? _caretPlace() {
    final head = widget.head;
    final c = head == null ? null : table.cellAt(head);
    return c == null ? null : (row: c.row, column: c.column, at: head! - c.text.start);
  }

  static int? _place(TableText t, int row, int column, int at) {
    final c = t.cell(row, column);
    return c == null ? null : c.text.start + at.clamp(0, c.text.length);
  }

  // MARK: Drawing

  /// A cell's room at the sides of its text, in gaps.
  static const _cellSide = 1.25;

  @override
  Widget build(BuildContext context) {
    final e = widget.styles;
    final theme = context.theme;
    final colors = theme.colors;
    final line = BorderSide(color: colors.border, width: theme.style.borderWidth);
    final radius = BorderRadius.circular(e.radius);
    final scaler = MediaQuery.textScalerOf(context);
    _fit.most = scaler.scale(TableFit.line) + e.gap * _cellSide * 2;
    measureAfterLayout();
    final bold = e.body.copyWith(fontWeight: FontWeight.w600);
    final grid = Table(
      key: gridKey,
      defaultColumnWidth: _fit.column,
      // Every cell as tall as its row: a tap anywhere in it is the cell's.
      defaultVerticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
      border: TableBorder(horizontalInside: line, verticalInside: line),
      children: [
        for (var r = 0; r < table.rowCount; r++)
          TableRow(
            decoration: r == 0 ? BoxDecoration(color: colors.muted) : null,
            children: [
              for (var c = 0; c < table.table.columns; c++) _cell(r, c, r == 0 ? bold : e.body, scaler),
            ],
          ),
      ],
    );
    return withHandles(
      Padding(
        padding: EdgeInsets.symmetric(vertical: e.cardSpace),
        child: ClipRRect(
          borderRadius: radius,
          child: DecoratedBox(
            key: _frameKey,
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(border: Border.fromBorderSide(line), borderRadius: radius),
            child: TableScroll(
              controller: sideways,
              fit: _fit,
              child: withGrips(grid, colors.primary, radius.topLeft),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cell(int row, int column, TextStyle style, TextScaler scaler) {
    final e = widget.styles;
    final padding = EdgeInsets.symmetric(horizontal: e.gap * _cellSide, vertical: e.gap * 0.75);
    final cell = table.cell(row, column);
    // A short row's missing cell: room, no text.
    if (cell == null) {
      return Padding(
        padding: padding,
        child: SizedBox(height: e.lineHeight(style, scaler)),
      );
    }
    final s = widget.selection;
    // A selection reaching past a cell's text that covers it all tints the cell, as a
    // spreadsheet does; within one cell, its text is selected.
    final t = cell.text;
    final whole =
        s != null &&
        !s.isEmpty &&
        s.start <= t.start &&
        s.end >= t.end &&
        (s.start < t.start || s.end > t.end);
    final marks = cellMarks(
      cell,
      head: widget.head,
      selection: whole ? null : s,
      composing: widget.composing,
      found: widget.found,
    );
    final text = Padding(
      padding: padding,
      child: tableCellText(
        _line(cell),
        _source,
        cell,
        marks,
        style: style,
        align: switch (table.table.alignments[column]) {
          TableAlignment.center => TextAlign.center,
          TableAlignment.right => TextAlign.right,
          _ => TextAlign.start,
        },
        styles: e,
        scaler: scaler,
        refs: widget.refs,
        footnote: switch (widget.footnotes) {
          final notes? => (mark) => notes.of(table.edits.block, mark, t.start),
          null => null,
        },
        missing: widget.missing,
        hovered: _hovered?.shifted(-t.start),
      ),
    );
    if (!whole) return text;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(color: e.selection),
      child: text,
    );
  }
}
