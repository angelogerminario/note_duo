import 'note_metadata.dart';

// Obsidian Tasks plugin fields: 📅 due, ⏳ scheduled, 🛫 start, ✅ done, ➕ created,
// ❌ cancelled, 🔁 recurrence, and the priority markers ⏬ 🔽 🔼 ⏫ 🔺; and the Reminder plugin's
// ⏰ beside them, a day and a time.

/// When to be reminded of a task (`⏰ 2026-12-18 14:30`, the Reminder plugin's): its day, its
/// minutes from midnight (null: no time written).
typedef TaskReminder = ({LocalDate day, int? minutes});

final class TaskFields {
  const TaskFields(
    this.text, {
    this.due,
    this.scheduled,
    this.start,
    this.completed,
    this.reminder,
    this.priority = TaskPriority.normal,
  });

  /// The task text without the fields, spaces collapsed.
  final String text;
  final LocalDate? due, scheduled, start, completed;
  final TaskReminder? reminder;
  final TaskPriority priority;
}

/// What a Tasks field says.
enum TaskFieldKind { due, scheduled, start, done, created, cancelled, reminder, priority, recurrence }

/// One Tasks field in a task's text: its emoji and value, as UTF-16 offsets `[start, end)` of
/// the text scanned (the editor shows it as a chip).
final class TaskFieldSpan {
  const TaskFieldSpan(this.kind, this.start, this.end, {this.date, this.minutes, this.priority, this.rule});

  final TaskFieldKind kind;
  final int start, end;

  /// The date of a date field.
  final LocalDate? date;

  /// A [TaskFieldKind.reminder]'s time, in minutes from midnight; null when it has none.
  final int? minutes;

  /// The level of a [TaskFieldKind.priority] marker.
  final TaskPriority? priority;

  /// A recurrence's rule as written (`every week`).
  final String? rule;

  @override
  bool operator ==(Object other) =>
      other is TaskFieldSpan &&
      other.kind == kind &&
      other.start == start &&
      other.end == end &&
      other.date == date &&
      other.minutes == minutes &&
      other.priority == priority &&
      other.rule == rule;

  @override
  int get hashCode => Object.hash(kind, start, end, date, minutes, priority, rule);

  @override
  String toString() =>
      'TaskFieldSpan(${kind.name} $start–$end${date == null ? '' : ' ${date!.iso}'}'
      '${minutes == null ? '' : ' ${minutes}min'}'
      '${priority == null ? '' : ' ${priority!.name}'}${rule == null ? '' : ' "$rule"'})';
}

const _dateKinds = {
  0x1F4C5: TaskFieldKind.due,
  0x23F3: TaskFieldKind.scheduled,
  0x1F6EB: TaskFieldKind.start,
  0x2705: TaskFieldKind.done,
  0x2795: TaskFieldKind.created,
  0x274C: TaskFieldKind.cancelled,
  0x23F0: TaskFieldKind.reminder,
};
const _priorities = {
  0x1F53A: TaskPriority.highest,
  0x23EB: TaskPriority.high,
  0x1F53C: TaskPriority.medium,
  0x1F53D: TaskPriority.low,
  0x23EC: TaskPriority.lowest,
};
const _recurrence = 0x1F501;
const _variationSelector = 0xFE0F;
final _time = RegExp(r' +([01]?\d|2[0-3]):([0-5]\d)(?!\d)');

/// The Tasks fields in a task's text, in order. A date emoji needs a `YYYY-MM-DD` date after
/// it (spaces between allowed), else it is text; a reminder's time (`HH:mm`) after its date is
/// its own; a recurrence runs to the next field.
List<TaskFieldSpan> taskFieldSpans(String s) {
  final spans = <TaskFieldSpan>[];
  int rune(int i) => s.codeUnitAt(i) >= 0xD800 && s.codeUnitAt(i) <= 0xDBFF && i + 1 < s.length
      ? 0x10000 + ((s.codeUnitAt(i) - 0xD800) << 10) + (s.codeUnitAt(i + 1) - 0xDC00)
      : s.codeUnitAt(i);
  int width(int r) => r > 0xFFFF ? 2 : 1;
  int skipSelector(int j) => j < s.length && s.codeUnitAt(j) == _variationSelector ? j + 1 : j;
  bool isField(int r) => _dateKinds.containsKey(r) || _priorities.containsKey(r);

  var i = 0;
  while (i < s.length) {
    final r = rune(i);
    final after = skipSelector(i + width(r));
    if (_dateKinds[r] case final kind?) {
      var j = after;
      while (j < s.length && s.codeUnitAt(j) == 0x20) {
        j++;
      }
      final date = j + 10 <= s.length ? LocalDate.tryParse(s.substring(j, j + 10)) : null;
      if (date != null) {
        final time = kind == TaskFieldKind.reminder ? _time.matchAsPrefix(s, j + 10) : null;
        final end = time?.end ?? j + 10;
        final minutes = time == null ? null : int.parse(time[1]!) * 60 + int.parse(time[2]!);
        spans.add(TaskFieldSpan(kind, i, end, date: date, minutes: minutes));
        i = end;
        continue;
      }
    } else if (_priorities[r] case final p?) {
      spans.add(TaskFieldSpan(TaskFieldKind.priority, i, after, priority: p));
      i = after;
      continue;
    } else if (r == _recurrence) {
      var j = after;
      while (j < s.length && !isField(rune(j))) {
        j += width(rune(j));
      }
      final rule = s.substring(after, j).trim();
      var end = j;
      while (end > after && (s.codeUnitAt(end - 1) == 0x20 || s.codeUnitAt(end - 1) == 0x09)) {
        end--;
      }
      spans.add(TaskFieldSpan(TaskFieldKind.recurrence, i, end, rule: rule));
      i = j;
      continue;
    }
    i += width(r);
  }
  return spans;
}

/// Extracts the Tasks fields from a task's display text.
TaskFields parseTaskFields(String s) {
  final out = StringBuffer();
  LocalDate? due, scheduled, start, completed;
  TaskReminder? reminder;
  var priority = TaskPriority.normal;
  var at = 0;
  for (final span in taskFieldSpans(s)) {
    out.write(s.substring(at, span.start));
    at = span.end;
    switch (span.kind) {
      case TaskFieldKind.due:
        due = span.date;
      case TaskFieldKind.scheduled:
        scheduled = span.date;
      case TaskFieldKind.start:
        start = span.date;
      case TaskFieldKind.done:
        completed = span.date;
      case TaskFieldKind.reminder:
        reminder = (day: span.date!, minutes: span.minutes);
      case TaskFieldKind.priority:
        priority = span.priority!;
      case TaskFieldKind.created || TaskFieldKind.cancelled || TaskFieldKind.recurrence:
    }
  }
  out.write(s.substring(at));
  final text = out.toString().split(RegExp(r'[ \t]+')).where((w) => w.isNotEmpty).join(' ');
  return TaskFields(
    text,
    due: due,
    scheduled: scheduled,
    start: start,
    completed: completed,
    reminder: reminder,
    priority: priority,
  );
}
