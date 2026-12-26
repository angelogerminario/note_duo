import 'editor_doc.dart';
import 'text_sel.dart';

/// One undo step: changes made together, undone together (in reverse).
final class UndoGroup {
  UndoGroup(this.changes, {required this.typing, required this.at});

  final List<DocChange> changes;

  /// Made by typing (joins the next keystrokes until a pause), not by a command.
  final bool typing;

  /// When the last change went in.
  DateTime at;

  TextSel get before => changes.first.before;
  TextSel get after => changes.last.after;
}

/// The note's undo stack (internal EDITOR §5): one per open note, shared by every tab showing it.
/// Typing groups until a pause of [pause], a jump of the caret or a command; each command is a
/// step of its own. Pure: the document replays the groups.
final class UndoHistory {
  UndoHistory({this.pause = const Duration(seconds: 1), this.limit = 200});

  final Duration pause;
  final int limit;
  final _undo = <UndoGroup>[];
  final _redo = <UndoGroup>[];
  bool _open = false; // whether the last group takes more typing

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// Adds [change]; typing joins the open group when it continues where the last change
  /// ended, within [pause].
  /// [join]: it is part of the last step (a key that makes two changes).
  void record(DocChange change, {required bool typing, bool join = false, DateTime? now}) {
    final at = now ?? DateTime.now();
    _redo.clear();
    final last = _undo.isEmpty ? null : _undo.last;
    if (join && last != null) {
      last.changes.add(change);
      last.at = at;
      _open = false;
      return;
    }
    final joins =
        typing &&
        _open &&
        last != null &&
        last.typing &&
        at.difference(last.at) < pause &&
        _continues(last.changes.last, change);
    if (joins) {
      last.changes.add(change);
      last.at = at;
    } else {
      _undo.add(UndoGroup([change], typing: typing, at: at));
      if (_undo.length > limit) _undo.removeAt(0);
    }
    _open = typing;
  }

  /// The next change starts a new group (the caret moved, the note was saved elsewhere).
  void breakGroup() => _open = false;

  /// The group to undo, moved to the redo stack; null when there is none.
  UndoGroup? popUndo() {
    if (_undo.isEmpty) return null;
    _open = false;
    return _redo.addAndReturn(_undo.removeLast());
  }

  /// The group to redo, moved back to the undo stack.
  UndoGroup? popRedo() {
    if (_redo.isEmpty) return null;
    _open = false;
    return _undo.addAndReturn(_redo.removeLast());
  }

  /// Forgets everything (the text was replaced from outside: offsets no longer hold).
  void clear() {
    _undo.clear();
    _redo.clear();
    _open = false;
  }

  /// Typing goes on at the caret the last change left: it inserts there or deletes up to it.
  static bool _continues(DocChange last, DocChange next) =>
      next.from == last.insertedEnd || next.from + next.removed.length == last.insertedEnd;
}

extension on List<UndoGroup> {
  UndoGroup addAndReturn(UndoGroup g) {
    add(g);
    return g;
  }
}
