import 'package:flutter/foundation.dart' show listEquals, mapEquals;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/design.dart';
import '../../renderers/math_view.dart' show blockTex;
import '../model/editor_doc.dart';
import '../model/editor_link.dart';
import 'block_display.dart';
import 'block_extent.dart';
import 'block_frame.dart';
import 'block_gutter.dart';
import 'block_indent.dart';
import 'block_spacing.dart';
import 'callout_view.dart';
import 'caret_layer.dart';
import 'editor_styles.dart';
import 'element_menu.dart';
import 'line_host.dart';
import 'line_painters.dart';
import 'link_hits.dart';
import 'properties_fold.dart';
import 'properties_view.dart';
import 'rendered_block.dart';
import 'table_chart_view.dart';
import 'table_view.dart';
import 'whole_display.dart';

export 'line_host.dart' show LineHost;

/// One block of the note, drawn from its source (internal EDITOR §2). The caret's block ([active])
/// shows its source; the others hide what Obsidian hides. The caret and the selection are
/// painted here, so a selection simply spans blocks.
class BlockLine extends StatefulWidget {
  const BlockLine({
    super.key,
    required this.block,
    required this.active,
    required this.selection,
    required this.composing,
    required this.host,
    required this.indent,
    this.space = BlockSpace.none,
    this.grid,
    this.chart,
    this.chartable = false,
    this.head,
    this.preview = false,
    this.startLink,
    this.endLink,
    this.folded,
    this.propertiesOpen = false,
    this.callout,
    this.found,
    this.refs,
    this.footnotes,
    this.look,
  });

  final EditorBlock block;
  final bool active;
  final FieldRange? selection;

  /// The block's cells when it is a table drawn as a grid (internal EDITOR §6): the caret goes
  /// through them.
  final TableText? grid;

  /// The grid table's chart (internal 1119): drawn in its place, under it while the caret is
  /// in it ([head]); null for a table without one.
  final ChartFence? chart;

  /// Whether the grid table can be made a chart (two columns, the note editable): its chart
  /// button.
  final bool chartable;

  /// Field offset of the selection's head while the editor has the focus, in a grid table
  /// only (its cell shows its markers).
  final int? head;

  /// The caret's block outside source mode: a formula, a diagram or an embed is drawn under
  /// its source too (internal EDITOR §6), so the block never shrinks when the caret comes in.
  final bool preview;
  final FieldRange? composing;
  final LineHost host;

  /// Where the block starts: its lists' gutters and its own.
  final BlockIndent indent;

  /// The room over the block, and an empty line's height.
  final BlockSpace space;

  /// Anchors of the selection handles, on the blocks holding the selection's ends.
  final LayerLink? startLink, endLink;

  /// A foldable callout header's state (its chevron); null for other blocks.
  final bool? folded;

  /// The properties' block: whether its rows are unfolded ([PropertiesFold]).
  final bool propertiesOpen;

  /// The block's place on a callout's card; null outside one.
  final CalloutLevels? callout;

  /// The page's find's matches in this block (painted under its text); null: none.
  final BlockFound? found;

  /// The note's link reference definitions; null: none.
  final LinkRefs? refs;

  /// The note's footnotes.
  final Footnotes? footnotes;

  /// [LineHost.look] as this line was made.
  final Object? look;

  /// Whether [other] draws the very same: all that a line is made from, compared by value. Its block's
  /// place in the note isn't drawn ([LineHost.blockNow]); the footnotes and link definitions count
  /// only where the block points at them.
  bool sameAs(BlockLine other) {
    final b = block.block, o = other.block.block;
    return other.block.id == block.id &&
        (identical(o, b) || o == b) &&
        other.look == look &&
        identical(other.host, host) &&
        other.active == active &&
        other.preview == preview &&
        other.head == head &&
        other.selection == selection &&
        other.composing == composing &&
        other.indent == indent &&
        other.space == space &&
        (other.grid == null) == (grid == null) && // read from the block alone
        other.chart == chart &&
        other.chartable == chartable &&
        identical(other.startLink, startLink) &&
        identical(other.endLink, endLink) &&
        other.folded == folded &&
        other.propertiesOpen == propertiesOpen &&
        mapEquals(other.callout, callout) &&
        other.found?.current == found?.current &&
        listEquals(other.found?.ranges, found?.ranges) &&
        (refs ?? LinkRefs.none).readsAs(b, other.refs ?? LinkRefs.none, o) &&
        (footnotes ?? Footnotes.none).readsAs(b, other.footnotes ?? Footnotes.none, o);
  }

  @override
  State<BlockLine> createState() => BlockLineState();
}

class BlockLineState extends State<BlockLine> implements PaintedLine {
  final _paragraphKey = GlobalKey();
  final _taskKey = GlobalKey();
  final _foldKey = GlobalKey();
  final _propertiesKey = GlobalKey();
  final _tableKey = GlobalKey<TableViewState>();

  @override
  BlockDisplay? display;

  @override
  void initState() {
    super.initState();
    widget.host.register(widget.block.id, this);
  }

  @override
  void didUpdateWidget(BlockLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.block.id != widget.block.id) {
      widget.host.unregister(oldWidget.block.id, this);
      widget.host.register(widget.block.id, this);
    }
  }

  // Out of the page before the frame is painted: nothing asks where it is any more.
  @override
  void deactivate() {
    widget.host.unregister(widget.block.id, this);
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    widget.host.register(widget.block.id, this);
  }

  @override
  void dispose() {
    widget.host.unregister(widget.block.id, this);
    super.dispose();
  }

  /// The line's block, where it is now.
  EditorBlock get block => widget.host.blockNow(widget.block);
  RenderBox? get box => context.findRenderObject() as RenderBox?;

  @override
  RenderParagraph? get paragraph {
    final p = _paragraphKey.currentContext?.findRenderObject();
    return p is RenderParagraph && p.attached && p.hasSize ? p : null;
  }

  /// A task's tap target (global): a finger high around its box, a little wider on the
  /// left; null for other blocks.
  Rect? get taskTarget {
    if (widget.block.kind != BlockKind.task) return null;
    final cell = _taskKey.currentContext?.findRenderObject();
    if (cell is! RenderBox || !cell.attached || !cell.hasSize) return null;
    final r = cell.localToGlobal(Offset.zero) & cell.size;
    const half = EditorStyles.fingerTarget / 2;
    return Rect.fromLTRB(r.left - widget.host.styles.gap, r.center.dy - half, r.right, r.center.dy + half);
  }

  /// A folded callout's chevron as a tap target (global, a finger's size), or the
  /// properties' chips; null elsewhere.
  Rect? get foldTarget {
    if (_propertiesKey.currentContext?.findRenderObject() case final RenderBox row
        when row.attached && row.hasSize) {
      return row.localToGlobal(Offset.zero) & row.size;
    }
    final chevron = _foldKey.currentContext?.findRenderObject();
    if (chevron is! RenderBox || !chevron.attached || !chevron.hasSize) return null;
    final center = chevron.localToGlobal(chevron.size.center(Offset.zero));
    return Rect.fromCenter(
      center: center,
      width: EditorStyles.fingerTarget,
      height: EditorStyles.fingerTarget,
    );
  }

  /// The table drawn for this block, if it is one.
  TableViewState? get table => _tableKey.currentState;

  /// The note offset under a global point.
  int offsetAt(Offset global) {
    final b = block;
    if (table case final t?) return b.start + t.offsetAt(global);
    // A chart drawn alone: a tap edits its table, from its first value.
    if (widget.grid case final t? when widget.chart != null) {
      final c = t.cell(1, 1) ?? t.cells.first;
      return b.start + c.text.end;
    }
    final p = paragraph;
    if (p == null || display == null) {
      final r = box;
      final below = r != null && r.globalToLocal(global).dy > r.size.height / 2;
      return below ? b.contentEnd : b.contentStart;
    }
    final position = p.getPositionForOffset(p.globalToLocal(global));
    return b.contentStart + display!.toField(position.offset).clamp(0, b.fieldText.length);
  }

  /// The link drawn under [global], in note offsets, or null.
  EditorLink? linkAt(Offset global) {
    if (table case final t?) return t.linkAt(global)?.shifted(block.start);
    return linkInLine(this, global)?.shifted(block.contentStart);
  }

  EditorLink? _hovered;

  /// The mouse is on [link] (in note offsets, one of this block's), or on none: it is underlined.
  void hover(EditorLink? link) {
    if (table case final t?) return t.hover(link?.shifted(-block.start));
    setState(() => _hovered = link?.shifted(-block.contentStart));
  }

  /// The global caret rect of a note offset in this block.
  Rect? caretRect(int offset) {
    if (table case final t?) return t.caretRect(offset - block.start);
    final p = paragraph;
    if (p == null || display == null) {
      final r = box;
      if (r == null || !r.hasSize) return null;
      return MatrixUtils.transformRect(r.getTransformTo(null), Rect.fromLTWH(0, 0, 2, r.size.height));
    }
    final b = block;
    final field = (offset - b.contentStart).clamp(0, b.fieldText.length);
    final position = TextPosition(offset: display!.toDisplay(field));
    final o = p.getOffsetForCaret(position, Rect.zero);
    final h = p.getFullHeightForCaret(position);
    return MatrixUtils.transformRect(p.getTransformTo(null), Rect.fromLTWH(o.dx, o.dy, 2, h));
  }

  /// Where the page draws the caret at a note offset in this block, [width] wide ([CaretLayer]).
  CaretPlace? caretPlace(int offset, {required double width, double? height}) {
    final b = block;
    if (widget.grid != null) return table?.caretPlace(offset - b.start, width: width);
    final field = (offset - b.contentStart).clamp(0, b.fieldText.length);
    return caretPlaceIn(this, field, width: width, height: height);
  }

  /// The ends of the line [offset] is on as laid out (a wrapped paragraph has many), in note offsets.
  (int, int)? laidLine(int offset) {
    final b = block, t = table;
    final from = t == null ? b.contentStart : b.start;
    final line = t == null ? laidLineOf(this, offset - from, b.fieldText.length) : t.laidLine(offset - from);
    return line == null ? null : (from + line.$1, from + line.$2);
  }

  /// The caret rect of a note offset relative to this block (the handles follow the block).
  Rect? localCaretRect(int offset) {
    final global = caretRect(offset);
    final b = box;
    if (global == null || b == null || !b.hasSize) return null;
    return b.globalToLocal(global.topLeft) & global.size;
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.host.styles;
    final b = widget.block.block;
    final style = widget.space.styleOf(blockStyle(b, e, active: widget.active));
    final scaler = MediaQuery.textScalerOf(context);
    final table = widget.grid;
    final formula = b.kind == BlockKind.math ? blockTex(b.innerText) : null;
    final diagram = diagramSource(b);
    final tex = widget.active ? null : formula;
    final props = widget.active || b.kind != BlockKind.frontmatter
        ? null
        : parseFrontmatter(b.source, widget.block.start);
    final mermaid = widget.active ? null : diagram;
    final rendered = table != null || tex != null || mermaid != null || (props != null && props.isNotEmpty);
    Widget content;
    if (props != null && props.isNotEmpty) {
      display = null;
      final host = widget.host;
      final view = PropertiesView(
        properties: props,
        styles: e,
        onCheckbox: host.canEdit ? host.setCheckbox : null,
      );
      content = _selected(
        PropertiesFold(
          headerKey: _propertiesKey,
          properties: props,
          open: widget.propertiesOpen,
          styles: e,
          child: view,
        ),
        e,
      );
    } else if (table != null) {
      display = null;
      content = switch (widget.chart) {
        final chart? => _charted(table, chart, e),
        null => _table(table, e),
      };
    } else if (tex != null) {
      display = null;
      content = _selected(renderedFormula(tex, e, onEdit: _edit), e);
    } else if (mermaid != null) {
      display = null;
      content = _selected(renderedDiagram(mermaid, e, onEdit: _edit), e);
    } else if (!widget.active && b.kind == BlockKind.rule) {
      display = null;
      content = _selected(ThematicBreak(styles: e, height: e.lineHeight(style, scaler)), e);
    } else {
      content = _text(style, scaler, e);
    }
    if (!widget.active && widget.folded != null) {
      content = Row(
        children: [
          Flexible(child: content),
          SizedBox(width: e.gap / 2),
          FoldChevron(key: _foldKey, folded: widget.folded!, color: e.dim, size: style.fontSize ?? 17),
        ],
      );
    }
    final label = widget.active || rendered || diagram != null ? null : wholeLabel(b);
    if (label != null && label.isNotEmpty) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.text.mutedXs),
          content,
        ],
      );
    }
    final id = widget.block.id;
    final more = ElementButton.of(
      widget.block,
      widget.host,
      active: widget.active,
      line: label != null && label.isNotEmpty ? e.gap * 2 : e.lineHeight(style, scaler),
    );
    // Its words keep clear of the ⋯, the same with the caret in it.
    if (more != null) {
      content = Padding(
        padding: EdgeInsets.only(right: more.room),
        child: content,
      );
    }
    final whole = b.kind.isWhole && !rendered;
    if (more != null && !whole && b.kind != BlockKind.calloutHeader) {
      content = Stack(fit: StackFit.passthrough, children: [content, more]);
    }
    final comment = !widget.active && isWholeComment(b);
    final frame = BlockFrame(
      block: b,
      styles: e,
      gutter: BlockGutter.of(
        widget.block,
        style,
        scaler,
        widget.host,
        widget.indent.gutter,
        key: _taskKey,
        footnote: b.kind == BlockKind.footnote ? (widget.footnotes?[b.label!]) : null,
      ),
      indent: widget.indent,
      space: widget.space,
      startLink: widget.startLink,
      endLink: widget.endLink,
      callout: widget.callout,
      more: b.kind == BlockKind.calloutHeader ? more : null,
      child: _withPreview(
        comment
            ? CommentLine(styles: e, child: content)
            : whole
            ? WholeBlockCard(styles: e, more: more, child: content)
            : content,
        formula,
        diagram,
        e,
      ),
    );
    return ReportExtent(onLayout: (width, height) => widget.host.laidOut(id, width, height), child: frame);
  }

  /// The caret into the block's source; null: the note can't be changed.
  VoidCallback? get _edit => widget.host.canEdit ? () => widget.host.editBlock(widget.block.id) : null;

  Widget _text(TextStyle style, TextScaler scaler, EditorStyles e) {
    final shown = display = blockDisplay(
      widget.block,
      style,
      e,
      active: widget.active,
      composing: widget.composing,
      code: widget.host.highlighter,
      embed: widget.host.embedOf,
      scaler: scaler,
      refs: widget.refs,
      footnotes: widget.footnotes,
      missing: widget.host.isMissing,
      hovered: _hovered,
    );
    final selection = widget.selection;
    final found = widget.found;
    final comment = !widget.active && isWholeComment(widget.block.block);
    final text = CustomPaint(
      painter: selection == null ? null : SelectionPainter(this, selection, e.selection),
      child: MarkedText(
        marks: shown.marks,
        looks: e.marks,
        child: Text.rich(
          shown.span,
          key: _paragraphKey,
          // Its lines' height in the text's own style too: a paragraph measures its caret again only
          // when that changes, not for a new strut (internal 2060).
          style: style,
          textScaler: scaler,
          maxLines: comment ? 1 : null,
          overflow: comment ? TextOverflow.ellipsis : null,
          // An embed's card is taller than a line: a forced strut would draw it over its neighbors.
          strutStyle:
              widget.block.kind.isWhole || (!widget.active && widget.block.block.source.contains('!['))
              ? null
              : StrutStyle.fromTextStyle(style, forceStrutHeight: true),
        ),
      ),
    );
    return found == null ? text : CustomPaint(painter: FoundPainter(this, found, e), child: text);
  }

  /// A grid table, the editor's state given in its source's offsets.
  Widget _table(TableText table, EditorStyles e) {
    final shift = widget.block.contentStart - widget.block.start; // a field offset → the block's
    SourceRange? range(FieldRange? r) => r == null ? null : SourceRange(r.from + shift, r.to + shift);
    final found = widget.found;
    return TableView(
      key: _tableKey,
      table: table,
      styles: e,
      host: widget.host.canEdit
          ? LineTableHost(widget.host, widget.block, charted: widget.chart != null)
          : null,
      chartable: widget.chartable,
      charted: widget.chart != null,
      head: widget.head == null ? null : widget.head! + shift,
      selection: range(widget.selection),
      composing: range(widget.composing),
      found: found == null || shift == 0
          ? found
          : (
              ranges: [for (final r in found.ranges) FieldRange(r.from + shift, r.to + shift)],
              current: found.current,
              pop: found.pop,
            ),
      caretVisible: widget.host.caretVisible,
      refs: widget.refs,
      footnotes: widget.footnotes,
      missing: widget.host.isMissing,
    );
  }

  /// A table's chart, alone outside the caret, under its grid with the caret in it.
  Widget _charted(TableText table, ChartFence chart, EditorStyles e) {
    final view = TableChartView(
      data: chartData(table.table, table.edits.block.source, rows: chart.rows),
      chart: chart,
      styles: e,
      commands: widget.host.canEdit ? LineChartHost(widget.host, widget.block.id) : null,
    );
    if (widget.head == null) return _selected(view, e);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_table(table, e), view]);
  }

  /// [child] with what the caret's block draws under its source ([BlockLine.preview]).
  Widget _withPreview(Widget child, String? formula, String? diagram, EditorStyles e) => widget.preview
      ? withPreview(child, e, formula: formula, diagram: diagram, cards: display?.under ?? const [])
      : child;

  /// A block without text (a rule) shows the selection as a tint over it.
  Widget _selected(Widget child, EditorStyles e) => widget.selection == null
      ? child
      : DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(color: e.selectionOver),
          child: child,
        );
}
