import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/text_marks.dart';
import '../model/editor_link.dart';
import 'block_display.dart';
import 'display_builder.dart';
import 'editor_styles.dart';
import 'inline_display.dart';
import 'line_painters.dart';

/// A grid table cell's text as laid out: its paragraph and the map between what it shows and
/// its text, for the painters and the hit tests (a block line's, per cell).
final class TableCellLine implements PaintedLine {
  final key = GlobalKey();

  @override
  BlockDisplay? display;

  @override
  RenderParagraph? get paragraph {
    final p = key.currentContext?.findRenderObject();
    return p is RenderParagraph && p.attached && p.hasSize ? p : null;
  }

  /// The offset in the cell's text at [global] (at most [length]), the nearest place in it.
  int? offsetAt(Offset global, int length) {
    final p = paragraph, d = display;
    if (p == null || d == null) return null;
    return d.toField(p.getPositionForOffset(p.globalToLocal(global)).offset).clamp(0, length);
  }

  /// The global caret rect of [offset] in the cell's text.
  Rect? caretRect(int offset) {
    final p = paragraph, d = display;
    if (p == null || d == null) return null;
    final position = TextPosition(offset: d.toDisplay(offset));
    final o = p.getOffsetForCaret(position, Rect.zero);
    final h = p.getFullHeightForCaret(position);
    return MatrixUtils.transformRect(p.getTransformTo(null), Rect.fromLTWH(o.dx, o.dy, 2, h));
  }

  /// The ends of the line [offset] is on as laid out, in the cell's text (at most [length]).
  (int, int)? laidLine(int offset, int length) => laidLineOf(this, offset, length);

  /// The paragraph's rect on the screen.
  Rect? get bounds {
    final p = paragraph;
    return p == null ? null : MatrixUtils.transformRect(p.getTransformTo(null), Offset.zero & p.size);
  }
}

/// What a cell shows of the editor's state, in its text's offsets: the caret, whether it is the
/// caret's cell (its Markdown markers shown, dimmed), the selection's part in it, the IME's
/// composing range, the page's find's matches.
typedef CellMarks = ({
  int? caret,
  bool active,
  FieldRange? selection,
  FieldRange? composing,
  BlockFound? found,
});

/// [cell]'s marks from the editor's state in the table's source ([selection] and [composing]
/// as ranges, [found] the find's matches in the block).
CellMarks cellMarks(
  PipeTableCell cell, {
  int? head,
  int? caret,
  SourceRange? selection,
  SourceRange? composing,
  BlockFound? found,
}) {
  final t = cell.text;
  FieldRange? part(int from, int to) {
    if (to < t.start || from > t.end) return null;
    final a = (from - t.start).clamp(0, t.length), z = (to - t.start).clamp(0, t.length);
    return z > a ? FieldRange(a, z) : null;
  }

  BlockFound? matches;
  if (found != null) {
    final ranges = <FieldRange>[];
    var current = -1;
    for (final (i, r) in found.ranges.indexed) {
      final p = part(r.from, r.to);
      if (p == null) continue;
      if (i == found.current) current = ranges.length;
      ranges.add(p);
    }
    if (ranges.isNotEmpty) matches = (ranges: ranges, current: current, pop: found.pop);
  }
  return (
    caret: caret != null && t.touches(caret) ? caret - t.start : null,
    active: head != null && t.touches(head),
    selection: selection == null || selection.isEmpty ? null : part(selection.start, selection.end),
    composing: composing == null ? null : part(composing.start, composing.end),
    found: matches,
  );
}

/// [cell]'s text drawn as the note's own (internal EDITOR §6): its inline Markdown, `<br>` breaking
/// the line, the markers shown dimmed in the caret's cell; the caret, the selection and the
/// find's matches painted by the editor's painters.
Widget tableCellText(
  TableCellLine line,
  String source,
  PipeTableCell cell,
  CellMarks marks, {
  required TextStyle style,
  required TextAlign align,
  required EditorStyles styles,
  required TextScaler scaler,
  required ValueListenable<bool> caretVisible,
  bool ghostCaret = false,
  LinkRefs? refs,
  Footnote? Function(InlineNode mark)? footnote,
  MissingLink? missing,
  EditorLink? hovered,
}) {
  final e = styles;
  final text = cell.text.of(source);
  final inline = parseInline(text, 0, null, false, refs);
  BlockDisplay drawn({required bool active, FieldRange? composing}) {
    final builder = DisplayBuilder(text, style, composing: composing);
    InlineDisplay(
      builder,
      e,
      active: active,
      breaks: true,
      footnote: footnote,
      scaler: scaler,
      missing: missing,
      hovered: hovered,
    ).draw(inline, style);
    return builder.build();
  }

  final display = line.display = drawn(active: marks.active, composing: marks.composing);
  final caret = marks.caret, selection = marks.selection, found = marks.found;
  Widget paragraph = CustomPaint(
    painter: selection == null ? null : SelectionPainter(line, selection, e.selection),
    foregroundPainter: caret == null
        ? null
        : CaretPainter(
            line,
            caret,
            ghostCaret ? const AlwaysStoppedAnimation(true) : caretVisible,
            ghostCaret ? e.dim : e.accent,
            width: e.caretWidth,
          ),
    child: MarkedText(
      marks: display.marks,
      looks: e.marks,
      child: Text.rich(
        display.span,
        key: line.key,
        textAlign: align,
        textScaler: scaler,
        strutStyle: StrutStyle.fromTextStyle(style, forceStrutHeight: true),
      ),
    ),
  );
  if (marks.active) {
    // The caret's cell is as wide as without its markers: the columns don't move as the caret
    // goes from cell to cell.
    final plain = drawn(active: false).span;
    if (!_hasWidgets(plain)) {
      paragraph = _WidthOf(
        plain,
        align: align,
        scaler: scaler,
        strut: StrutStyle.fromTextStyle(style, forceStrutHeight: true),
        child: paragraph,
      );
    }
  }
  return found == null ? paragraph : CustomPaint(painter: FoundPainter(line, found, e), child: paragraph);
}

bool _hasWidgets(InlineSpan span) {
  var found = false;
  span.visitChildren((s) => !(found = s is PlaceholderSpan));
  return found;
}

/// Its child, asking for [span]'s width (what a table's columns are sized by).
class _WidthOf extends SingleChildRenderObjectWidget {
  const _WidthOf(this.span, {required this.align, required this.scaler, required this.strut, super.child});

  final InlineSpan span;
  final TextAlign align;
  final TextScaler scaler;
  final StrutStyle strut;

  TextPainter _painter(BuildContext context) => TextPainter(
    text: span,
    textAlign: align,
    textDirection: Directionality.of(context),
    textScaler: scaler,
    strutStyle: strut,
  );

  @override
  RenderWidthOf createRenderObject(BuildContext context) => RenderWidthOf(_painter(context));

  @override
  void updateRenderObject(BuildContext context, RenderWidthOf renderObject) =>
      renderObject.painter = _painter(context);
}

/// Its child, asking to be as wide as [painter]'s text on one line.
class RenderWidthOf extends RenderProxyBox {
  RenderWidthOf(this._painter);

  TextPainter _painter;
  double? _width;

  set painter(TextPainter value) {
    final same = value.text == _painter.text && value.textScaler == _painter.textScaler;
    _painter.dispose();
    _painter = value;
    if (same) return;
    _width = null;
    markNeedsLayout();
  }

  /// The text's width on one line.
  double get plainWidth => _width ??= (_painter..layout()).maxIntrinsicWidth;

  // As narrow as the text shown allows (the child's own: a word with its markers isn't
  // broken), else as wide as without them.
  @override
  double computeMaxIntrinsicWidth(double height) =>
      math.max(plainWidth, super.computeMinIntrinsicWidth(height));

  @override
  void dispose() {
    _painter.dispose();
    super.dispose();
  }
}
