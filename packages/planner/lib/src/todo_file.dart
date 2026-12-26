import 'package:obsidian_md/obsidian_md.dart';

import 'days.dart';

// The to-dos: one note, `To-do.md` (FILE_FORMATS.md "The to-do list"). Its `## ` headings are
// the lists, its `- [ ]` lines the to-dos, a day and a priority as the Tasks plugin writes them
// (`📅 2026-12-01`, `⏫`; `✅ 2026-11-27` when done), more lines its place, link and notes. It is
// read and changed with the Kanban board's code (a list is a lane), each change a slice of the
// text: Obsidian shows a plain checklist, the Tasks plugin sees the dates.

/// The note's path in the vault.
const todoPath = 'To-do.md';

/// The note a vault without one gets with its first to-do ([TodoFile.added] on empty text).
const firstListTitle = 'Inbox';

/// One to-do: a card of a lane.
final class Todo {
  const Todo({
    required this.card,
    required this.list,
    required this.title,
    this.due,
    this.reminder,
    this.priority = TaskPriority.normal,
    this.done = false,
    this.doneOn,
    this.place,
    this.link,
    this.notes,
  });

  final KanbanCard card;

  /// Its list's index in [TodoFile.lists].
  final int list;

  /// Its first line's words without the Tasks fields.
  final String title;
  final LocalDate? due;

  /// When to be reminded of it (`⏰`).
  final TaskReminder? reminder;
  final TaskPriority priority;
  final bool done;

  /// The day it was ticked (`✅`), when the line has it.
  final LocalDate? doneOn;

  /// Its more lines: `📍 ` the place, a line that is only a link, the rest its notes.
  final String? place, link, notes;

  /// Where it starts in the note: it names the to-do until the note changes.
  int get at => card.range.start;

  bool get flagged => priority.index > TaskPriority.normal.index;

  /// Flagged as urgent: its notification comes through a Focus.
  bool get urgent => priority == TaskPriority.highest;

  /// Not done and its day gone by ([today] and on, it shows on today too).
  bool isLate(LocalDate today) => !done && due != null && due!.compareTo(today) < 0;
}

/// A list: a `## ` heading and its to-dos.
final class TodoList {
  const TodoList(this.lane, this.items);

  final KanbanLane lane;
  final List<Todo> items;

  String get title => lane.title;
  int get open => items.where((t) => !t.done).length;
}

/// `To-do.md` read: its lists and to-dos, and the changes to it (each the new text).
final class TodoFile {
  TodoFile(this.text) : board = parseKanban(text) {
    lists = [
      for (final (i, lane) in board.lanes.indexed)
        TodoList(lane, [for (final card in lane.cards) _read(card, i)]),
    ];
  }

  final String text;
  final KanbanBoard board;
  late final List<TodoList> lists;

  Iterable<Todo> get all => lists.expand((l) => l.items);

  /// The to-do starting at [at] ([Todo.at]), or null.
  Todo? todoAt(int at) => all.where((t) => t.at == at).firstOrNull;

  /// [was] (a to-do of an older text) in this one: the to-do with its words ([title] after a
  /// rename) in its list ([list] after a move), the nearest to where it was when several are
  /// alike; null when it is gone.
  Todo? findAgain(Todo was, {String? title, int? list}) {
    final words = title ?? was.title, into = list ?? was.list;
    Todo? best;
    for (final t in all) {
      if (t.title != words || t.list != into) continue;
      if (best == null || (t.at - was.at).abs() < (best.at - was.at).abs()) best = t;
    }
    return best;
  }

  /// [todo] of the text [was], when only its own lines changed since (its words edited in the note,
  /// or by a sync): what stands in its place now. Null when anything else in its list changed.
  Todo? changedInPlace(TodoFile was, Todo todo) {
    if (todo.list >= was.lists.length || todo.list >= lists.length) return null;
    final before = was.lists[todo.list], now = lists[todo.list];
    if (before.title != now.title || before.items.length != now.items.length) return null;
    Todo? found;
    for (final (i, t) in before.items.indexed) {
      if (t.at == todo.at) {
        found = now.items[i];
      } else if (t.card.text != now.items[i].card.text) {
        return null;
      }
    }
    return found;
  }

  /// Whether [text] reads as a to-do's link on a line of its own.
  static bool isLink(String text) => _onlyLink.hasMatch(text.trim());

  /// [text] as a to-do's link: a web address without its `https://` gets it (else its line would
  /// read as a note).
  static String asLink(String text) {
    final link = text.trim();
    final bare = !isLink(link) && RegExp(r'^[^\s:/]+\.[^\s:/]{2,}(:\d+)?(/\S*)?$').hasMatch(link);
    return bare && !link.contains('@') ? 'https://$link' : link;
  }

  Todo _read(KanbanCard card, int list) {
    final lines = card.text.split('\n');
    final fields = parseTaskFields(lines.first);
    String? place, link;
    final notes = <String>[];
    for (final l in lines.skip(1)) {
      final t = l.trim();
      if (place == null && t.startsWith('📍')) {
        place = t.substring('📍'.length).trim();
      } else if (link == null && _onlyLink.hasMatch(t)) {
        link = t;
      } else {
        notes.add(l.trimRight());
      }
    }
    final body = notes.join('\n').trim();
    return Todo(
      card: card,
      list: list,
      title: fields.text,
      due: fields.due,
      reminder: fields.reminder,
      priority: fields.priority,
      done: card.checkedIn(text),
      doneOn: fields.completed,
      place: place == null || place.isEmpty ? null : place,
      link: link,
      notes: body.isEmpty ? null : body,
    );
  }

  /// [todo] ticked (with the day it was done, as the Tasks plugin does) or open again.
  String toggled(Todo todo, LocalDate today) {
    final done = !todo.done;
    final edits = [checkKanbanCard(todo.card, done)];
    final (start, end) = _line(todo.card);
    final mark = _spans(todo.card).where((s) => s.kind == TaskFieldKind.done).firstOrNull;
    if (done && mark == null) {
      edits.add(TextEdit(SourceRange.at(end), ' ✅ ${today.iso}'));
    } else if (!done && mark != null) {
      edits.add(TextEdit(_withSpaceBefore(start + mark.start, start + mark.end), ''));
    }
    return _apply(edits);
  }

  /// [todo] due on [due], or with no day (null).
  String withDue(Todo todo, LocalDate? due) {
    final (start, end) = _line(todo.card);
    final spans = _spans(todo.card);
    final field = spans.where((s) => s.kind == TaskFieldKind.due).firstOrNull;
    if (field == null) {
      if (due == null) return text;
      // Next to the reminder, if it has one (the Reminder plugin wants nothing between them).
      final after = spans.where((s) => s.kind == TaskFieldKind.reminder).firstOrNull;
      return _apply([TextEdit(SourceRange.at(after == null ? end : start + after.end), ' 📅 ${due.iso}')]);
    }
    return _apply([
      due == null
          ? TextEdit(_withSpaceBefore(start + field.start, start + field.end), '')
          : TextEdit(SourceRange(start + field.start, start + field.end), '📅 ${due.iso}'),
    ]);
  }

  /// [todo] with a reminder at [at] (null: none). A new one goes after the words, before the
  /// Tasks fields, with the day next to it: the Tasks plugin reads its fields from the line's end
  /// and stops at one it doesn't know.
  String withReminder(Todo todo, TaskReminder? at) {
    final (start, end) = _line(todo.card);
    final spans = _spans(todo.card);
    final field = spans.where((s) => s.kind == TaskFieldKind.reminder).firstOrNull;
    if (field != null) {
      return _apply([
        at == null
            ? TextEdit(_withSpaceBefore(start + field.start, start + field.end), '')
            : TextEdit(SourceRange(start + field.start, start + field.end), reminderMark(at)),
      ]);
    }
    if (at == null) return text;
    if (spans.isEmpty) return _apply([TextEdit(SourceRange.at(end), ' ${reminderMark(at)}')]);
    final first = spans.first, next = spans.elementAtOrNull(1);
    if (first.kind == TaskFieldKind.priority && next?.kind == TaskFieldKind.due) {
      final line = text.substring(start, end);
      final mark = line.substring(first.start, first.end), day = line.substring(next!.start, next.end);
      return _apply([
        TextEdit(SourceRange(start + first.start, start + next.end), '${reminderMark(at)} $day $mark'),
      ]);
    }
    return _apply([TextEdit(SourceRange.at(start + first.start), '${reminderMark(at)} ')]);
  }

  /// [todo] with [priority] (the flag: [TaskPriority.high], urgent [TaskPriority.highest], or
  /// [TaskPriority.normal]).
  String withPriority(Todo todo, TaskPriority priority) {
    final (start, end) = _line(todo.card);
    final field = _spans(todo.card).where((s) => s.kind == TaskFieldKind.priority).firstOrNull;
    final mark = priorityMark(priority);
    if (field == null) return mark == null ? text : _apply([TextEdit(SourceRange.at(end), ' $mark')]);
    return _apply([
      mark == null
          ? TextEdit(_withSpaceBefore(start + field.start, start + field.end), '')
          : TextEdit(SourceRange(start + field.start, start + field.end), mark),
    ]);
  }

  /// [todo] with the words [title], its fields kept.
  String renamed(Todo todo, String title) {
    final (start, end) = _line(todo.card);
    final line = text.substring(start, end);
    final fields = [for (final s in taskFieldSpans(line)) line.substring(s.start, s.end)];
    return _apply([
      TextEdit(SourceRange(start, end), [_oneLine(title), ...fields].join(' ')),
    ]);
  }

  /// [todo] with its more lines: [place], [link], [notes] (null or empty: none).
  String withDetails(Todo todo, {String? place, String? link, String? notes}) {
    final first = todo.card.text.split('\n').first;
    return _apply([
      editKanbanCard(text, todo.card, [first, ..._more(place, link, notes)].join('\n')),
    ]);
  }

  /// A new to-do at the end of list [list] (null: the first; none yet: an Inbox made for it).
  String added(
    String title, {
    int? list,
    LocalDate? due,
    TaskReminder? reminder,
    TaskPriority priority = TaskPriority.normal,
    String? place,
    String? link,
    String? notes,
  }) {
    final day = due == null ? null : '📅 ${due.iso}', mark = priorityMark(priority);
    final card = [
      [
        _oneLine(title),
        if (reminder == null) ...[?mark, ?day] else ...[reminderMark(reminder), ?day, ?mark],
      ].join(' '),
      ..._more(place, link, notes),
    ].join('\n');
    if (board.lanes.isEmpty) {
      return '${text.trim().isEmpty ? '' : text}${_gap()}## $firstListTitle\n\n${kanbanCardMarkdown(card)}';
    }
    return _apply([addKanbanCard(text, board, board.lanes[list ?? 0], card)]);
  }

  String deleted(Todo todo) => _apply([deleteKanbanCard(todo.card)]);

  /// [todo] moved to the end of list [list].
  String moved(Todo todo, int list) {
    final lane = board.lanes[list];
    return _apply(moveKanbanCard(text, board, todo.card, lane, lane.cards.length) ?? const []);
  }

  /// A new list named [title] after the last one (the first: a heading at the note's end).
  String withList(String title) {
    if (board.lanes.isNotEmpty) return _apply([addKanbanLane(text, board, title)]);
    return '${text.trim().isEmpty ? '' : text}${_gap()}## ${_oneLine(title)}\n';
  }

  /// What goes before a heading added at the end: a blank line after the text, if any.
  String _gap() =>
      text.trim().isEmpty ? '' : (text.endsWith('\n\n') ? '' : (text.endsWith('\n') ? '\n' : '\n\n'));

  String listRenamed(int list, String title) => _apply([renameKanbanLane(text, board.lanes[list], title)]);

  /// List [list] taken out with its to-dos.
  String listDeleted(int list) => _apply([deleteKanbanLane(board.lanes[list])]);

  /// The card's first line after `- [ ] `, to its end (its fields are on it).
  (int, int) _line(KanbanCard card) {
    final start = card.checkAt + 3;
    var end = text.indexOf('\n', start);
    if (end < 0 || end > card.range.end) end = card.range.end;
    while (end > start && (text.codeUnitAt(end - 1) == 0x20 || text.codeUnitAt(end - 1) == 0x0D)) {
      end--;
    }
    // A block id at the end stays at the end.
    if (card.blockId case final id? when !card.idLast && text.substring(start, end).endsWith(' ^$id')) {
      end -= id.length + 2;
    }
    return (start, end);
  }

  List<TaskFieldSpan> _spans(KanbanCard card) {
    final (start, end) = _line(card);
    return taskFieldSpans(text.substring(start, end));
  }

  SourceRange _withSpaceBefore(int start, int end) =>
      SourceRange(start > 0 && text.codeUnitAt(start - 1) == 0x20 ? start - 1 : start, end);

  String _apply(List<TextEdit> edits) => EditResult(edits, const SourceRange.at(0)).applyTo(text);
}

final _onlyLink = RegExp(r'^(https?|obsidian|mailto|tel|facetime):\S+$');

List<String> _more(String? place, String? link, String? notes) => [
  if (place != null && place.trim().isNotEmpty) '📍 ${_oneLine(place)}',
  if (link != null && link.trim().isNotEmpty) _oneLine(link),
  if (notes != null && notes.trim().isNotEmpty)
    for (final l in notes.trim().split('\n')) l.trimRight().isEmpty ? '' : l.trimRight(),
];

String _oneLine(String s) => s.trim().replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ');

/// A reminder as the Reminder plugin writes it: `⏰ 2026-12-18 14:30`.
String reminderMark(TaskReminder r) =>
    '⏰ ${r.day.iso}${r.minutes == null ? '' : ' ${two(r.minutes! ~/ 60)}:${two(r.minutes! % 60)}'}';

/// The Tasks plugin's mark for [p], or null for [TaskPriority.normal].
String? priorityMark(TaskPriority p) => switch (p) {
  TaskPriority.highest => '🔺',
  TaskPriority.high => '⏫',
  TaskPriority.medium => '🔼',
  TaskPriority.low => '🔽',
  TaskPriority.lowest => '⏬',
  TaskPriority.normal => null,
};
