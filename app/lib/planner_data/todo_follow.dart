import 'dart:async' show unawaited;

import 'package:planner/planner.dart';

import 'todo_edits.dart';

/// A to-do kept hold of while `To-do.md` changes: found again in each new text by its words and its
/// list, by those it is about to have ([expect]), or in its place when only its own lines changed.
class TodoFollow {
  TodoFollow(this.todo, this._file);

  /// As last found.
  Todo todo;
  TodoFile _file;
  String? _title;
  int? _list;

  /// Its list's title, as last found.
  String? get listTitle => _file.lists.elementAtOrNull(todo.list)?.title;

  /// Before a change made here: the words or the list it will have after it.
  void expect({String? title, int? list}) {
    _title = title;
    _list = list;
  }

  /// It in [file]; null when it is gone.
  Todo? find(TodoFile file) {
    final found =
        (_title == null && _list == null ? null : file.findAgain(todo, title: _title, list: _list)) ??
        file.findAgain(todo) ??
        file.changedInPlace(_file, todo);
    if (found == null) return null;
    _title = _list = null;
    _file = file;
    return todo = found;
  }
}

/// A to-do's link, place and notes as typed in its editor (null: none).
typedef TypedDetails = ({String? link, String? place, String? notes});

/// What was typed for [follow]'s to-do written to `To-do.md`: its link, place and notes, then its
/// words ([title]; empty: as they were), each when it changed. False when the to-do is gone.
bool writeTyped(TodoEdits edits, TodoFollow follow, String title, TypedDetails details) {
  TodoFile file() => TodoFile(edits.document?.doc.text ?? '');
  final todo = follow.find(file()), words = title.trim();
  if (todo == null) return false;
  if (_changed(todo, details)) {
    edits.setDetails(todo, place: details.place, link: details.link, notes: details.notes);
  }
  final now = follow.find(file());
  if (now == null || words.isEmpty || words == now.title) return true;
  follow.expect(title: words);
  edits.rename(now, words);
  return true;
}

/// [follow]'s to-do went from `To-do.md` (a sync, its note) while it was edited: what was typed and
/// not yet written is kept as a new to-do with its day, flag and reminder, in its list. False when
/// nothing was typed.
bool keepTyped(TodoEdits edits, TodoFollow follow, String title, TypedDetails details) {
  final was = follow.todo, words = title.trim();
  if ((words.isEmpty || words == was.title) && !_changed(was, details)) return false;
  final list = follow.listTitle;
  unawaited(
    edits.add(
      words.isEmpty ? was.title : words,
      list: TodoFile(edits.document?.doc.text ?? '').lists.where((l) => l.title == list).firstOrNull,
      due: was.due,
      reminder: was.reminder,
      priority: was.priority,
      place: details.place,
      link: details.link,
      notes: details.notes,
    ),
  );
  return true;
}

bool _changed(Todo todo, TypedDetails typed) =>
    typed.link != _said(todo.link) || typed.place != _said(todo.place) || typed.notes != _said(todo.notes);

String? _said(String? s) => s == null || s.trim().isEmpty ? null : s.trim();
