import 'package:obsidian_md/obsidian_md.dart';

import 'editor_doc.dart';
import 'text_sel.dart';

/// One replacement in the note and the selection after it: what a keyboard change or a
/// command becomes (one transaction, one undo step).
final class DocEdit {
  const DocEdit(this.from, this.to, this.insert, this.selection);

  final int from, to;
  final String insert;
  final TextSel selection;

  /// Changes nothing in the text (a rule that only moves the caret, or refuses).
  bool get isNoop => from == to && insert.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is DocEdit &&
      other.from == from &&
      other.to == to &&
      other.insert == insert &&
      other.selection == selection;

  @override
  int get hashCode => Object.hash(from, to, insert, selection);

  @override
  String toString() => 'DocEdit($from, $to, "${insert.replaceAll('\n', r'\n')}", $selection)';
}

/// A change typed on the keyboard (an IME delta, in note offsets) as the editor applies it:
/// through `EditEngine`'s rules (Return continues lists, smart Backspace, auto-pairs; internal EDITOR
/// §3), like CodeMirror's input handlers. While the IME is composing it goes in as typed.
DocEdit keyboardEdit(
  EditorDoc doc,
  EditEngine engine,
  int from,
  int to,
  String insert,
  TextSel after, {
  required bool composing,
}) {
  final sel = doc.selection;
  if (!composing) {
    final caret = sel.isCollapsed && from == to && from == sel.head;
    final command = switch (insert) {
      '\n' when caret => const InsertNewline(),
      // One unit deleted before the caret (also a line ending: the caret at a line's start).
      '' when sel.isCollapsed && to == sel.head && (to - from == 1 || to == doc.blockAt(to).contentStart) =>
        const Backspace(),
      final t when t.length == 1 && t != '\n' && (caret || (from == sel.start && to == sel.end)) => Typed(t),
      _ => null,
    };
    if (command != null) {
      if (_engineEdit(doc, engine, command, sel.range) case final edit?) return edit;
    }
  }
  final (a, b) = _wholeLineEndings(doc.text, from, to);
  final text = insert == '\n' ? doc.lineEnding : insert;
  return DocEdit(
    a,
    b,
    text,
    a == from && b == to && text == insert ? after : TextSel.collapsed(a + text.length),
  );
}

/// A command (a hardware key, a menu) on the selection; null when it doesn't apply here.
/// With [at] it acts on the line at that offset instead (a tap on a checkbox) and the
/// selection stays where it was, moved by the edit.
DocEdit? commandEdit(EditorDoc doc, EditEngine engine, EditCommand command, {int? at}) {
  if (at == null) return _engineEdit(doc, engine, command, doc.selection.range);
  final edit = _engineEdit(doc, engine, command, SourceRange(at, at));
  if (edit == null) return null;
  final delta = edit.insert.length - (edit.to - edit.from);
  int map(int o) => o <= edit.from
      ? o
      : o >= edit.to
      ? o + delta
      : edit.from + (o - edit.from).clamp(0, edit.insert.length);
  return DocEdit(edit.from, edit.to, edit.insert, doc.selection.map(map));
}

DocEdit? _engineEdit(EditorDoc doc, EditEngine engine, EditCommand command, SourceRange range) {
  final result = engine.apply(command, doc.text, range);
  return result == null ? null : _resultEdit(doc, result, range);
}

/// `![[target]]` for each of [targets], on its own line at [offset] (a paste, a drop).
DocEdit? embedEdit(EditorDoc doc, EditEngine engine, List<String> targets, int offset) =>
    paragraphsEdit(doc, engine, [for (final t in targets) '![[$t]]'], offset);

/// [paragraphs], each on its own line at [offset]: a drop's embeds and links.
DocEdit? paragraphsEdit(EditorDoc doc, EditEngine engine, List<String> paragraphs, int offset) {
  if (paragraphs.isEmpty) return null;
  final at = offset.clamp(0, doc.text.length);
  return _resultEdit(doc, engine.insertParagraphs(paragraphs, at, doc.text), SourceRange(at, at));
}

/// Where a file dropped at [offset] goes: the end of the line there (its start, when it is on that),
/// after a block that can't hold it (a table, code, the properties). `below`: under that line, so
/// the mark drawn for it goes there (internal 1982).
({int offset, bool below}) fileLanding(EditorDoc doc, int offset) {
  final text = doc.text, block = doc.blockAt(offset.clamp(0, text.length));
  var at = offset.clamp(0, text.length);
  if (block.kind.isWhole && (at > block.start || block.kind == BlockKind.frontmatter)) {
    return (offset: block.end, below: true);
  }
  final onStart = at == 0 || text.codeUnitAt(at - 1) == 0x0A;
  if (onStart) return (offset: at, below: block.contentEnd == block.start);
  while (at < text.length && text.codeUnitAt(at) != 0x0A) {
    at++;
  }
  return (offset: at, below: true);
}

/// [edits] of the note's text as one edit, the selection kept on its text (moved by what
/// changed before it): the table editor's changes.
DocEdit? sliceEdit(EditorDoc doc, List<TextEdit> edits) {
  if (edits.isEmpty) return null;
  int moved(int o) {
    var by = 0;
    for (final e in edits) {
      if (e.range.end <= o) {
        by += e.replacement.length - (e.range.end - e.range.start);
      } else if (e.replacement.isEmpty && e.range.start < o) {
        by -= o - e.range.start; // the text it was in is gone
      }
    }
    return o + by;
  }

  final s = doc.selection;
  return _resultEdit(
    doc,
    EditResult(edits, SourceRange(moved(s.start), moved(s.end))),
    SourceRange.at(s.start),
  );
}

/// [result] (in note offsets) as one edit of [doc], its selection as it says.
DocEdit editOf(EditorDoc doc, EditResult result) => _resultEdit(doc, result, result.selection);

DocEdit _resultEdit(EditorDoc doc, EditResult result, SourceRange range) {
  final text = doc.text;
  final selection = TextSel.of(result.selection);
  final edit = result.coalesced(text);
  if (edit == null) return DocEdit(range.start, range.start, '', selection);
  final crlf = doc.lineEnding == '\r\n';
  return crlf
      ? _withCrlf(edit, selection)
      : DocEdit(edit.range.start, edit.range.end, edit.replacement, selection);
}

/// In a CRLF note, the engine's new lines get the note's line ending; the selection after
/// moves with the `\r`s added before it.
DocEdit _withCrlf(TextEdit edit, TextSel selection) {
  final from = edit.range.start, insert = edit.replacement;
  final out = StringBuffer();
  final added = <int>[]; // positions in [insert] where a `\r` went in
  for (var i = 0; i < insert.length; i++) {
    final unit = insert.codeUnitAt(i);
    if (unit == 0x0A && (i == 0 || insert.codeUnitAt(i - 1) != 0x0D)) {
      added.add(i);
      out.write('\r');
    }
    out.writeCharCode(unit);
  }
  int map(int o) {
    if (o <= from) return o;
    if (o >= from + insert.length) return o + added.length;
    return o + added.where((i) => i < o - from).length;
  }

  return DocEdit(from, edit.range.end, out.toString(), selection.map(map));
}

/// Widens `[from, to)` so it never splits a CRLF: deleting the `\n` of one deletes its `\r`.
(int, int) _wholeLineEndings(String text, int from, int to) {
  bool inside(int at) =>
      at > 0 && at < text.length && text.codeUnitAt(at - 1) == 0x0D && text.codeUnitAt(at) == 0x0A;
  if (from == to) return (from, to);
  return (inside(from) ? from - 1 : from, inside(to) ? to + 1 : to);
}
