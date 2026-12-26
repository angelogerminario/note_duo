import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart' show LocalDate, TaskPriority, TaskReminder;
import 'package:planner/planner.dart';
import 'package:vault/vault.dart';

import '../editor/editor.dart';
import '../services/services.dart';
import 'today.dart';

/// `To-do.md` in the vault (FILE_FORMATS.md "The to-do list").
final todoNotePath = VaultPath(todoPath);

/// `To-do.md` open: the same [NoteDocument] a tab showing the note edits (one per note), so
/// the To-do screen, the calendar and the note change one text, each change one undo step,
/// saved as typing is. Null when there is no vault or no such note yet (it opens when the
/// note appears).
final todoDocumentProvider = noteDocumentProvider(todoNotePath);

/// `To-do.md` as it is now: an empty one while the note doesn't exist; null while it opens.
/// Read again when the note's text changes (an edit here or in a tab, a sync), not when only
/// its selection does.
final todoFileProvider = NotifierProvider.autoDispose<TodoFileNow, TodoFile?>(TodoFileNow.new);

class TodoFileNow extends Notifier<TodoFile?> {
  @override
  TodoFile? build() {
    final opened = ref.watch(todoDocumentProvider);
    final document = opened.value;
    if (document == null) return opened.isLoading ? null : TodoFile('');
    void changed() {
      if (document.doc.text != state?.text) state = TodoFile(document.doc.text);
    }

    document.addListener(changed);
    ref.onDispose(() => document.removeListener(changed));
    return TodoFile(document.doc.text);
  }
}

/// The changes to the to-dos; null while no vault is open or it can't be written.
final todoEditsProvider = Provider.autoDispose<TodoEdits?>((ref) {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  if (session == null || session.readOnly) return null;
  return TodoEdits(
    vault: session.vault,
    document: ref.watch(todoDocumentProvider).value,
    today: () => ref.read(todayProvider),
    onFailed: (error, stack) => ref.read(saveProblemsProvider.notifier).report('the to-do', error, stack),
  );
});

/// The to-dos' changes, each an edit of `To-do.md`'s open [document] (one undo step, saved as
/// typing is). A to-do or a list given is looked up in the note as it is now; one changed
/// meanwhile (a sync, the note's tab) is left alone. The first to-do of a vault without the
/// note writes it, with an Inbox list (internal 899).
final class TodoEdits {
  TodoEdits({required this.vault, required this.document, required this.today, this.onFailed});

  final Vault vault;

  /// Null while `To-do.md` doesn't exist.
  final NoteDocument? document;
  final DateTime Function() today;

  /// Told when the note couldn't be made (one there already tells its own failures).
  final void Function(Object error, StackTrace stack)? onFailed;

  bool get canEdit => document?.canEdit ?? true;

  TodoFile get _file => TodoFile(document?.doc.text ?? '');

  /// [todo] in the note as it is now: the same lines at the same place.
  Todo? _now(TodoFile file, Todo todo) {
    final now = file.todoAt(todo.at);
    return now != null && now.card.text == todo.card.text ? now : null;
  }

  /// The list [list] is now: the same title at the same place in the lists.
  int? _listNow(TodoFile file, TodoList list) {
    for (final (i, l) in file.lists.indexed) {
      if (l.title == list.title && l.lane.heading == list.lane.heading) return i;
    }
    return null;
  }

  void _change(Todo todo, String Function(TodoFile file, Todo now) edit) {
    final file = _file;
    if (_now(file, todo) case final now?) _take(edit(file, now));
  }

  void _take(String next) {
    if (document case final document?) applyText(document, next);
  }

  void toggle(Todo todo) => _change(todo, (f, t) => f.toggled(t, localDateOf(today())));

  void setDue(Todo todo, LocalDate? due) => _change(todo, (f, t) => f.withDue(t, due));

  void setReminder(Todo todo, TaskReminder? reminder) => _change(todo, (f, t) => f.withReminder(t, reminder));

  void setPriority(Todo todo, TaskPriority priority) => _change(todo, (f, t) => f.withPriority(t, priority));

  void rename(Todo todo, String title) {
    if (title.trim().isNotEmpty) _change(todo, (f, t) => f.renamed(t, title));
  }

  void setDetails(Todo todo, {String? place, String? link, String? notes}) =>
      _change(todo, (f, t) => f.withDetails(t, place: place, link: link, notes: notes));

  void delete(Todo todo) => _change(todo, (f, t) => f.deleted(t));

  void move(Todo todo, TodoList list) {
    final file = _file;
    final to = _listNow(file, list), now = _now(file, todo);
    if (to != null && now != null && now.list != to) _take(file.moved(now, to));
  }

  /// A new to-do at the end of [list] (null: the first list; a vault without `To-do.md` gets
  /// the note with it). Whether it was taken: false when the note couldn't be made.
  Future<bool> add(
    String title, {
    TodoList? list,
    LocalDate? due,
    TaskReminder? reminder,
    TaskPriority priority = TaskPriority.normal,
    String? place,
    String? link,
    String? notes,
  }) async {
    if (title.trim().isEmpty) return false;
    final file = _file;
    final index = list == null ? null : _listNow(file, list);
    if (list != null && index == null) return false;
    final next = file.added(
      title,
      list: index,
      due: due,
      reminder: reminder,
      priority: priority,
      place: place,
      link: link,
      notes: notes,
    );
    if (document != null) {
      _take(next);
      return true;
    }
    return _make(
      next,
      (now) => now.added(
        title,
        due: due,
        reminder: reminder,
        priority: priority,
        place: place,
        link: link,
        notes: notes,
      ),
    );
  }

  /// `To-do.md` made with [text]; made meanwhile (a sync, another window), [add] to it: an open tab
  /// takes the change. Whether it was written ([onFailed] is told if not).
  Future<bool> _make(String text, String Function(TodoFile now) add) async {
    try {
      try {
        await vault.create(todoNotePath, encodeText(text));
      } on VaultAlreadyExists {
        await vault.writeText(todoNotePath, add(TodoFile(await vault.readText(todoNotePath))));
      }
      return true;
    } on Object catch (error, stack) {
      onFailed?.call(error, stack);
      return false;
    }
  }

  /// A new list named [title] after the last one (a vault without `To-do.md` gets the note,
  /// with that list).
  Future<void> addList(String title) async {
    final name = title.trim();
    if (name.isEmpty) return;
    if (document != null) return _take(_file.withList(name));
    await _make(TodoFile('').withList(name), (now) => now.withList(name));
  }

  void renameList(TodoList list, String title) {
    final file = _file;
    if (_listNow(file, list) case final i? when title.trim().isNotEmpty) {
      _take(file.listRenamed(i, title.trim()));
    }
  }

  void deleteList(TodoList list) {
    final file = _file;
    if (_listNow(file, list) case final i?) _take(file.listDeleted(i));
  }
}

/// [document]'s text made [next] by one edit (one undo step): what lies between the start and
/// the end both share, never half an emoji. The selection keeps its place around it. Null when
/// nothing changed.
DocChange? applyText(NoteDocument document, String next) {
  final text = document.doc.text;
  if (text == next) return null;
  final shorter = math.min(text.length, next.length);
  var start = 0;
  while (start < shorter && text.codeUnitAt(start) == next.codeUnitAt(start)) {
    start++;
  }
  var end = 0;
  while (end < shorter - start &&
      text.codeUnitAt(text.length - 1 - end) == next.codeUnitAt(next.length - 1 - end)) {
    end++;
  }
  if (start > 0 && _isLead(text.codeUnitAt(start - 1))) start--;
  if (end > 0 && _isTrail(text.codeUnitAt(text.length - end))) end--;
  final from = start, to = text.length - end;
  final insert = next.substring(start, next.length - end);
  final grown = insert.length - (to - from);
  final selection = document.doc.selection.map(
    (o) => o <= from ? o : (o >= to ? o + grown : from + insert.length),
  );
  return document.apply(DocEdit(from, to, insert, selection));
}

bool _isLead(int unit) => unit >= 0xD800 && unit <= 0xDBFF;

bool _isTrail(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;
