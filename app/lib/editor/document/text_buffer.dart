import 'package:flutter/foundation.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../model/block_extents.dart';
import '../model/editor_doc.dart';
import '../model/keyboard_rules.dart';
import '../model/text_sel.dart';
import '../model/undo_history.dart';

/// Text the block editor edits: its blocks ([doc]), the selection and the undo history. A
/// note keeps it in its file (`NoteDocument`); a canvas text card in the canvas.
abstract class TextBuffer extends ChangeNotifier {
  TextBuffer({required String text, List<SourceBlock>? blocks, this.engine = const EditEngine()})
    : doc = EditorDoc(text, blocks: blocks);

  final EditEngine engine;
  final EditorDoc doc;
  final history = UndoHistory();

  /// The heights the editor measured for its blocks, so the text shown again (in another tab,
  /// after back) keeps its place.
  final extents = BlockExtents();

  bool get canEdit;

  /// Where it is kept is gone (the note's file was deleted).
  bool get isMissing => false;

  /// Where text from elsewhere last landed (internal EDITOR §7: the editor tints those blocks a
  /// moment); [incomingId] grows with each arrival.
  List<SourceRange> get incoming => const [];
  int get incomingId => 0;

  /// The text changed (an edit, an undo): keep it.
  @protected
  void edited();

  /// Keeps what is unsaved now (the app goes to the background).
  Future<void> flush() async {}

  // MARK: Edits

  /// Applies [edit] as one transaction (one replacement, one undo step unless [typing]
  /// continues the last one, or it [join]s the last step) and schedules the save. Null when
  /// nothing changed.
  DocChange? apply(DocEdit edit, {bool typing = false, bool join = false}) {
    if (!canEdit) return null;
    if (edit.isNoop) {
      doc.select(edit.selection);
      notifyListeners();
      return null;
    }
    final change = doc.replace(edit.from, edit.to, edit.insert, selection: edit.selection);
    history.record(change, typing: typing, join: join);
    edited();
    notifyListeners();
    return change;
  }

  /// Applies [edit] outside the undo history (a flashcard's record after an answer, internal
  /// 1381): the selection and the blocks map through it, the history clears as for text from
  /// elsewhere (its offsets no longer hold), and it is saved as typing is. Whether it changed.
  bool applyAside(TextEdit edit) {
    if (!canEdit) return false;
    final text = doc.text.replaceRange(edit.range.start, edit.range.end, edit.replacement);
    if (doc.adopt(text) == null) return false;
    history.clear();
    edited();
    notifyListeners();
    return true;
  }

  /// [command] on the selection through `EditEngine` (with [at], on the line at that offset,
  /// the selection kept: a tap on a checkbox); false when it doesn't apply here.
  bool run(EditCommand command, {int? at}) {
    if (!canEdit) return false;
    final edit = commandEdit(doc, engine, command, at: at);
    if (edit == null) return false;
    apply(edit);
    return true;
  }

  /// Moves the selection; a jump ends the typing group (the next keystrokes undo apart).
  void select(TextSel selection, {bool jump = true}) {
    doc.select(selection);
    if (jump) history.breakGroup();
    notifyListeners();
  }

  /// Puts the caret at [offset] and asks the editor to bring its block to the top of the page
  /// (a heading picked in the outline); the editor takes the request once ([takeReveal]).
  void reveal(int offset) {
    _revealing = doc.clamp(offset);
    select(TextSel.collapsed(_revealing!));
  }

  int? _revealing;

  /// The offset [reveal] asked for, once.
  int? takeReveal() {
    final at = _revealing;
    _revealing = null;
    return at;
  }

  bool undo() => _replay(history.popUndo(), backwards: true);

  bool redo() => _replay(history.popRedo(), backwards: false);

  bool _replay(UndoGroup? group, {required bool backwards}) {
    if (group == null || !canEdit) return false;
    if (backwards) {
      for (final c in group.changes.reversed) {
        doc.replace(c.from, c.insertedEnd, c.removed);
      }
      doc.select(group.before);
    } else {
      for (final c in group.changes) {
        doc.replace(c.from, c.from + c.removed.length, c.inserted);
      }
      doc.select(group.after);
    }
    edited();
    notifyListeners();
    return true;
  }
}
