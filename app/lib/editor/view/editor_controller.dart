import 'package:flutter/services.dart';
import 'package:obsidian_md/obsidian_md.dart'
    show EditCommand, Indent, InsertLink, InsertNewline, Outdent, ToggleInline, TurnInto;

import '../document/text_buffer.dart';
import '../model/editor_doc.dart';
import '../model/keyboard_rules.dart';
import '../model/motion.dart';
import '../model/table_input.dart';
import '../model/text_sel.dart';
import 'editor_actions.dart';
import 'table_view.dart';

/// What [EditorController] needs of the note on screen: where the text is drawn, the focus,
/// and how a selection or an edit is shown.
abstract interface class EditorView {
  TextBuffer get document;
  bool get canEdit;
  bool get hasFocus;
  Rect? caretRect(int offset);
  int? offsetAtGlobal(Offset global);

  /// The ends of the line [offset] is on as laid out; null while it isn't drawn as text.
  (int, int)? laidLine(int offset);

  /// Scrolls by a page ([smooth]: glided); false at the note's end already.
  bool scrollPage(bool forward, {bool smooth});
  void scrollToEdge(bool forward);

  /// [f] once the next frame is laid out.
  void afterLayout(VoidCallback f);

  /// Block [id]'s grid table as drawn, and its rect on the screen.
  TableViewState? tableView(int id);
  Rect? blockBounds(int id);

  /// Moves the selection ([EditorCommands.select]); [keepGoal]: ↑ and ↓ keep their x.
  void select(TextSel selection, {bool pin, bool keepGoal, bool reveal});

  /// After an edit (an undo too): the caret blinks again from shown and stays in view.
  void edited();
  Future<void> paste();
}

/// The note's editing, apart from how it is drawn: the commands of the keys, the toolbar and
/// the menus ([EditorCommands]) on [view]'s document. In a grid table (internal EDITOR §6) they go
/// through its cells: ↑ and ↓ from row to row, Tab to the next cell, Return to the cell below,
/// what is deleted or pasted kept a table's ([tableGuard]). The editor's state is its
/// [view]; a host reaches it as `NoteEditorState.commands`.
class EditorController implements EditorCommands {
  EditorController(this.view);

  final EditorView view;

  TextBuffer get document => view.document;
  bool get canEdit => view.canEdit;

  @override
  EditorDoc get doc => document.doc;

  @override
  bool get hasFocus => view.hasFocus;

  @override
  void select(TextSel selection, {bool pin = false, bool keepGoal = false, bool reveal = true}) =>
      view.select(selection, pin: pin, keepGoal: keepGoal, reveal: reveal);

  @override
  Future<void> paste() => view.paste();

  @override
  void copy({bool cut = false}) {
    final s = doc.selection;
    if (s.isCollapsed) return;
    Clipboard.setData(ClipboardData(text: doc.text.substring(s.start, s.end)));
    if (cut) replaceSelection('');
  }

  Rect? caretRect(int offset) => view.caretRect(offset);
  int? offsetAtGlobal(Offset global) => view.offsetAtGlobal(global);
  TableViewState? tableView(int id) => view.tableView(id);
  Rect? blockBounds(int id) => view.blockBounds(id);
  void edited() => view.edited();

  double? _goalX; // the x ↑ and ↓ keep through short lines

  /// The next ↑ or ↓ starts from the caret's own x.
  void forgetGoal() => _goalX = null;

  @override
  int? get caretTable {
    final i = doc.blockIndexAt(doc.selection.head);
    return doc.gridOf(doc.blocks[i]) == null ? null : i;
  }

  @override
  void moveVertically(bool forward, {required bool extend}) {
    final s = doc.selection;
    final rect = caretRect(s.head);
    int target;
    if (rect == null) {
      target = forward ? doc.text.length : 0;
    } else {
      final x = _goalX ??= rect.center.dx;
      final table = caretTable;
      if (table != null) {
        final b = doc.blocks[table];
        final step = tableView(b.id)?.verticalStep(s.head - b.start, x, forward);
        if (step != null) {
          target = b.start + step;
        } else {
          // Out of the table: the line past its edge, at the goal's x.
          final box = blockBounds(b.id);
          final found = box == null
              ? null
              : offsetAtGlobal(Offset(x, forward ? box.bottom + 3 : box.top - 3));
          if (found != null && doc.blockAt(found).id != b.id) {
            target = found;
          } else if (extend) {
            target = forward ? doc.text.length : 0;
          } else {
            if (canEdit) document.apply(leaveEdit(doc, table, forward: forward));
            edited();
            return;
          }
        }
      } else {
        int? lineAt(double y) {
          final found = offsetAtGlobal(Offset(x, y));
          final foundRect = found == null ? null : caretRect(found);
          // Another line: its middle off this one's (a line's end may sit a little lower).
          return foundRect == null || (foundRect.center.dy - rect.center.dy).abs() < rect.height / 2
              ? null
              : found;
        }

        // Past what the block draws beyond its text (a formula or a diagram under its source),
        // else on the first or last line: to the note's start or end, as text views do.
        final box = blockBounds(doc.blockAt(s.head).id);
        target =
            lineAt(forward ? rect.bottom + 3 : rect.top - 3) ??
            (box == null ? null : lineAt(forward ? box.bottom + 3 : box.top - 3)) ??
            (forward ? doc.text.length : 0);
      }
    }
    select(extend ? TextSel(s.anchor, target) : TextSel.collapsed(target), keepGoal: true);
  }

  @override
  int lineEdge(int head, bool forward, {bool collapsed = true}) {
    final (from, to) = doc.lineAround(head);
    final line = view.laidLine(head);
    if (line == null) return forward ? to : from;
    final edge = (forward ? line.$2 : line.$1).clamp(from, to);
    if (!forward || edge == to || edge <= head) return edge;
    // The caret at a wrapped line's end is drawn on the next line: it stays before the space there
    // (before the last letter, with none).
    final here = caretRect(head), there = caretRect(edge);
    final wraps = here != null && there != null && there.center.dy - here.center.dy > here.height / 2;
    return wraps && (collapsed || doc.text[edge - 1] == ' ') ? charStep(doc, edge, false) : edge;
  }

  @override
  void movePage(bool forward, {required bool extend}) {
    final caret = caretRect(doc.selection.head), x = _goalX ??= caret?.center.dx;
    void to(int target) {
      final s = doc.selection;
      select(extend ? TextSel(s.anchor, target) : TextSel.collapsed(target), keepGoal: true);
    }

    if (!view.scrollPage(forward)) return to(forward ? doc.text.length : 0);
    if (caret == null || x == null) return;
    // The caret stays where it was on the screen, the note a page on under it.
    view.afterLayout(() => to(offsetAtGlobal(Offset(x, caret.center.dy)) ?? doc.selection.head));
  }

  @override
  void scrollPage(bool forward) => view.scrollPage(forward, smooth: true);

  @override
  void scrollToEdge(bool forward) => view.scrollToEdge(forward);

  @override
  void transpose() {
    final s = doc.selection;
    final (from, to) = doc.lineAround(s.head);
    if (!canEdit || !s.isCollapsed || s.head == from) return;
    final end = s.head == to ? to : charStep(doc, s.head, true);
    final middle = charStep(doc, end, false);
    if (middle <= from) return;
    final start = charStep(doc, middle, false);
    select(TextSel(start, end));
    replaceSelection(doc.text.substring(middle, end) + doc.text.substring(start, middle));
  }

  /// A delete key: the selection, else from the caret to [other] (through the editing rules,
  /// so Backspace at a list item's start removes its marker first). Refused at a cell's edge;
  /// from a line next to a table, the caret goes into it instead.
  @override
  void deleteSelectionOr(int Function(int head) other, {required bool forward}) {
    if (!canEdit) return;
    final s = doc.selection;
    final (a, b) = s.isCollapsed
        ? (forward ? (s.head, other(s.head)) : (other(s.head), s.head))
        : (s.start, s.end);
    if (a == b) return;
    final plain = DocEdit(a, b, '', TextSel.collapsed(a));
    final edit = guarded(
      keyboardEdit(doc, document.engine, a, b, '', TextSel.collapsed(a), composing: false),
      plain,
    );
    if (edit == null) {
      if (s.isCollapsed && caretTable == null) select(TextSel.collapsed(forward ? b : a));
      return;
    }
    document.apply(edit);
    edited();
  }

  /// [edit] (a rule's rewrite of [plain]) kept a grid table's: else [plain], else null.
  DocEdit? guarded(DocEdit edit, DocEdit plain, {bool composing = false}) =>
      tableGuard(doc, edit, composing: composing) ??
      (edit == plain ? null : tableGuard(doc, plain, composing: composing));

  @override
  bool runCommand(EditCommand command, {bool ofBlock = false}) {
    if (!canEdit) return false;
    if (command is TurnInto && !ofBlock && doc.blockAt(doc.selection.start).block.isVerbatim) return false;
    if (caretTable != null) {
      final key = switch (command) {
        Indent() => CellKey.next,
        Outdent() => CellKey.previous,
        InsertNewline() => CellKey.down,
        _ => null,
      };
      if (key != null) return cellCommand(key);
      // In a cell only what stays on its text: styles and links, not a line's (a list, a
      // heading, a block moved).
      if (command is! ToggleInline && command is! InsertLink) return false;
    }
    final edit = commandEdit(doc, document.engine, command);
    final kept = edit == null ? null : tableGuard(doc, edit, across: false);
    if (kept == null) return false;
    document.apply(kept);
    edited();
    return true;
  }

  @override
  bool cellCommand(CellKey key) {
    if (!canEdit) return false;
    final r = cellKey(doc, key);
    if (r == null) return false;
    document.apply(r.edit);
    if (r.leave) {
      // Return on an empty last row: the row goes and the caret leaves, one undo step.
      document.apply(leaveEdit(doc, doc.blockIndexAt(doc.selection.head), forward: true), join: true);
    }
    edited();
    return true;
  }

  @override
  bool leaveCaretTable() {
    final table = caretTable;
    if (table == null) return false;
    document.apply(leaveEdit(doc, table, forward: true));
    edited();
    return true;
  }

  @override
  void replaceSelection(String text) {
    if (!canEdit) return;
    final s = doc.selection;
    final edit = tableGuard(doc, DocEdit(s.start, s.end, text, TextSel.collapsed(s.start + text.length)));
    if (edit == null) return;
    document.apply(edit);
    edited();
  }

  @override
  void undo() {
    if (document.undo()) edited();
  }

  @override
  void redo() {
    if (document.redo()) edited();
  }
}
