import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart' show restoreKanbanCard;
import 'package:planner/planner.dart';

import '../design/design.dart';
import '../editor/editor.dart';
import 'todo_edits.dart';

/// Deletes [todo]; a notice puts it back in its list.
void deleteTodo(Notices notices, TodoEdits edits, Todo todo) {
  final document = edits.document;
  if (document == null) return;
  final before = document.doc.text, file = TodoFile(before);
  final list = file.lists.elementAtOrNull(todo.list);
  final place = list?.items.indexWhere((t) => t.at == todo.at) ?? 0;
  edits.delete(todo);
  if (document.doc.text == before) return;
  offerPutBack(
    notices,
    document,
    message: 'To-do deleted',
    key: const Key('todo-deleted'),
    putBack: (text) => restoreKanbanCard(
      text,
      lane: list?.title ?? firstListTitle,
      index: place,
      source: todo.card.range.of(before),
    ),
  );
}
