import 'package:obsidian_md/obsidian_md.dart';

import 'editor_doc.dart';
import 'keyboard_rules.dart';
import 'text_sel.dart';

// A grid table's cells are text like the rest of the note (internal EDITOR §6):
// one caret, one keyboard. What goes into them is kept a table's.

/// [edit] as it goes into a note with grid tables: unchanged when it touches none; in one
/// table, a slice of its cells ([TableText.input]: a `|` escaped, a line break `<br>`, an empty
/// cell padded); reaching out of a table, the cells it covers emptied and the text outside
/// deleted, the table's lines kept (all of a table, from before it to after it, goes as text);
/// typed on the line right under a table, a line ending first (the line would be one of its
/// rows). Null: refused (Backspace at a cell's start, Delete at its end).
///
/// [across] false: an edit reaching out of a table is refused too (a command, such as bold, on
/// a selection from a paragraph into a table: it would empty the cells).
DocEdit? tableGuard(EditorDoc doc, DocEdit edit, {bool composing = false, bool across = true}) {
  if (!doc.gridTables) return edit;
  final from = edit.from, to = edit.to, blocks = doc.blocks;
  final touched = <EditorBlock>[];
  for (var i = doc.blockIndexAt(from); i < blocks.length && blocks[i].start <= to; i++) {
    final b = blocks[i];
    if (doc.gridOf(b) == null) continue;
    final last = i == blocks.length - 1;
    final inside = from == to ? from >= b.start && (from < b.end || last) : from < b.end && to > b.start;
    if (inside) touched.add(b);
  }
  if (touched.isEmpty) return _underTable(doc, edit, composing);

  // In one table.
  final one = touched.first;
  if (touched.length == 1 && from >= one.start && (to < one.end || (to == one.end && one == blocks.last))) {
    final r = doc.gridOf(one)!.input(from - one.start, to - one.start, edit.insert, composing: composing);
    if (r == null) return null;
    final e = r.edits.length == 1 ? r.edits.single : null;
    // As asked: kept whole, with its own caret (a rule's, the keyboard's).
    if (e != null &&
        e.range == SourceRange(from - one.start, to - one.start) &&
        e.replacement == edit.insert) {
      return edit;
    }
    return _within(doc, one, r);
  }

  // Out of tables: the cells covered emptied, the text outside deleted, the lines kept.
  if (!across) return null;
  final s = doc.text, edits = <TextEdit>[];
  var text = edit.insert, cursor = from;
  int? caret;
  void outside(int a, int z) {
    if (a >= z) return;
    edits.add(TextEdit(SourceRange(a, z), text));
    caret ??= a + text.length;
    text = '';
  }

  for (final b in touched) {
    if (from <= b.start && to >= b.end) continue; // all of it: it goes with the text
    final t = doc.gridOf(b)!;
    if (cursor < b.start) outside(cursor, _lineEndingsBefore(s, b.start, cursor));
    final a = from <= b.start ? t.cells.first.text.start : t.snap(from - b.start);
    final z = to >= b.end ? t.cells.last.text.end : t.snap(to - b.start);
    final r = t.input(a, z < a ? a : z, text);
    if (r != null) {
      edits.addAll([for (final e in r.edits) _shift(e, b.start)]);
      caret ??= b.start + r.selection.start;
      text = '';
    }
    cursor = _lineEndingsAfter(s, b.end);
  }
  if (cursor < to) outside(cursor, to);
  if (edits.isEmpty) return null;
  final at = caret ?? from;
  return editOf(doc, EditResult(edits, SourceRange.at(at)));
}

/// The keys that go through a grid table's cells.
enum CellKey {
  /// Tab: the next cell, its text selected; past the last, a new row.
  next,

  /// Shift-Tab: the cell before, its text selected.
  previous,

  /// Return: the cell below; past the last row a new one, and on an empty last row out of the
  /// table (the row goes), as Return on an empty list item ends the list.
  down,

  /// Shift-Return: a line break in the cell (`<br>`).
  lineBreak,
}

/// What [key] does with the caret in a grid table; null when it isn't in one. `leave`: the
/// caret then goes out of the table, after it ([leaveEdit]).
({DocEdit edit, bool leave})? cellKey(EditorDoc doc, CellKey key) {
  final s = doc.selection, b = doc.blockAt(s.head), t = doc.gridOf(b);
  final k = t?.indexAt(s.head - b.start) ?? -1;
  if (t == null || k < 0) return null;
  final c = t.cells[k];
  ({DocEdit edit, bool leave}) go(TextSel to) =>
      (edit: DocEdit(s.head, s.head, '', to.map((o) => o + b.start)), leave: false);
  TextSel all(PipeTableCell c) => c.content.isEmpty ? TextSel.collapsed(c.text.start) : TextSel.of(c.content);
  switch (key) {
    case CellKey.next:
      if (k + 1 < t.cells.length) return go(all(t.cells[k + 1]));
      return (edit: _rowAdded(doc, b, t, 0), leave: false);
    case CellKey.previous:
      return go(k > 0 ? all(t.cells[k - 1]) : s.map((o) => o - b.start));
    case CellKey.down:
      if (c.row + 1 < t.rowCount) {
        final below = t.cell(c.row + 1, c.column) ?? t.row(c.row + 1).last;
        return go(TextSel.collapsed(below.text.end));
      }
      final empty = t.row(c.row).every((c) => c.content.isEmpty);
      if (c.row > 0 && empty && t.rowCount > 2) {
        final edits = t.edits.deleteRow(c.row - 1);
        final above = _after(b, edits, (t) => t.cell(c.row - 1, c.column)?.text.end);
        return (edit: editOf(doc, _shifted(edits, b.start, above)), leave: true);
      }
      return (edit: _rowAdded(doc, b, t, c.column), leave: false);
    case CellKey.lineBreak:
      final r = t.input(s.start - b.start, s.end - b.start, '\n');
      return r == null ? null : (edit: _within(doc, b, r), leave: false);
  }
}

/// The caret out of block [i] (a table) after it ([forward]) or before it, never on a line that
/// would join it (internal 393): the next line past the blank one closing it, else a new one
/// after a blank one at the note's end; the line before, past a blank one, else a new first
/// line.
DocEdit leaveEdit(EditorDoc doc, int i, {required bool forward}) {
  final blocks = doc.blocks, s = doc.selection, nl = doc.lineEnding;
  bool blank(int j) => blocks[j].kind == BlockKind.blank;
  DocEdit go(int at) => DocEdit(s.head, s.head, '', TextSel.collapsed(at));
  if (forward) {
    final next = i + 1;
    if (next < blocks.length && !blank(next)) return go(blocks[next].start);
    if (next + 1 < blocks.length) return go(blocks[next + 1].start);
    final end = doc.text.length;
    final insert = blocks[i].block.source.endsWith('\n') ? nl : nl + nl;
    return DocEdit(end, end, insert, TextSel.collapsed(end + insert.length));
  }
  final previous = i - 1;
  if (previous >= 0 && !blank(previous)) return go(doc.caretEnd(blocks[previous]));
  if (previous >= 1) return go(doc.caretEnd(blocks[previous - 1]));
  final insert = previous == 0 ? nl : nl + nl;
  return DocEdit(0, 0, insert, const TextSel.collapsed(0));
}

/// A row added at the table's end, the caret in its cell [column].
DocEdit _rowAdded(EditorDoc doc, EditorBlock b, TableText t, int column) {
  final edits = t.edits.insertRow(t.table.rows.length);
  final at = _after(
    b,
    edits,
    (t) => (t.cell(t.rowCount - 1, column) ?? t.row(t.rowCount - 1).last).text.start,
  );
  return editOf(doc, _shifted(edits, b.start, at));
}

/// Where [where] puts the caret in block [b]'s table once [edits] are made (its source offset).
int? _after(EditorBlock b, List<TextEdit> edits, int? Function(TableText t) where) {
  final source = EditResult(edits, SourceRange.at(0)).applyTo(b.block.source);
  final blocks = splitBlocks(source);
  final t = blocks.isEmpty ? null : TableText.of(blocks.first);
  return t == null || t.cells.isEmpty ? null : where(t);
}

EditResult _shifted(List<TextEdit> edits, int by, int? caret) => EditResult([
  for (final e in edits) _shift(e, by),
], SourceRange.at(by + (caret ?? (edits.isEmpty ? 0 : edits.first.range.start))));

DocEdit _within(EditorDoc doc, EditorBlock b, EditResult r) =>
    editOf(doc, EditResult([for (final e in r.edits) _shift(e, b.start)], r.selection.shift(b.start)));

TextEdit _shift(TextEdit e, int by) => TextEdit(e.range.shift(by), e.replacement);

/// Text typed at the start of the blank line right under a grid table goes on a line of its
/// own: a line ending first.
DocEdit _underTable(EditorDoc doc, DocEdit edit, bool composing) {
  final insert = edit.insert;
  if (composing || insert.isEmpty || insert.startsWith('\n') || insert.startsWith('\r')) return edit;
  final i = doc.blockIndexAt(edit.from), b = doc.blocks[i];
  if (i == 0 || b.start != edit.from || b.kind != BlockKind.blank || doc.gridOf(doc.blocks[i - 1]) == null) {
    return edit;
  }
  final nl = doc.lineEnding;
  return DocEdit(
    edit.from,
    edit.to,
    nl + insert,
    edit.selection.map((o) => o >= edit.from ? o + nl.length : o),
  );
}

/// [at] moved back over the line endings before it, not before [floor].
int _lineEndingsBefore(String s, int at, int floor) {
  var k = at;
  while (k > floor && (s.codeUnitAt(k - 1) == 0x0A || s.codeUnitAt(k - 1) == 0x0D)) {
    k--;
  }
  return k;
}

/// [at] moved on over the line endings after it.
int _lineEndingsAfter(String s, int at) {
  var k = at;
  while (k < s.length && (s.codeUnitAt(k) == 0x0A || s.codeUnitAt(k) == 0x0D)) {
    k++;
  }
  return k;
}
