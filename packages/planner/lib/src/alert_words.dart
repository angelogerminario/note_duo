import 'days.dart';
import 'event.dart';

// What the notifications say. A notification shows at the time it was planned for, so its words
// can count from there ("In 10 minutes").

/// How a time is written.
typedef Clock = String Function(DateTime time);

/// "In 10 minutes, at 09:30 · Mill Street 12", "Tomorrow at 09:30", "Now".
String timedWords(Occurrence o, DateTime at, {bool hideTitles = false, Clock clock = hhmm}) {
  final time = clock(o.start), minutes = o.start.difference(at).inMinutes;
  final when = minutes <= 0
      ? 'Now, until ${clock(o.end)}'
      : sameDay(at, o.start) || minutes < 12 * 60
      ? 'In ${_length(minutes)}, at $time'
      : '${nearDay(o.start, at) ?? shortDay(o.start)} at $time';
  return _with(when, hideTitles ? null : o.event.location);
}

/// "Today", "Tomorrow, until Sun 21 Dec · Rome", "In 3 days, Sat 20 Dec".
String allDayWords(Occurrence o, int daysBefore, {bool hideTitles = false}) {
  final when = switch (daysBefore) {
    <= 0 => 'Today',
    1 => 'Tomorrow',
    final n => 'In $n days, ${shortDay(o.start)}',
  };
  return _with(o.overDays ? '$when, until ${shortDay(o.end)}' : when, hideTitles ? null : o.event.location);
}

/// "Due today · Groceries", "Due tomorrow", "Was due Mon 15 Dec"; with no day, its list alone.
String todoWords(DateTime? due, DateTime at, String? list) {
  if (due == null) return list ?? 'Reminder';
  final near = nearDay(due, at)?.toLowerCase() ?? shortDay(due);
  return _with('${daysBetween(at, due) < 0 ? 'Was due' : 'Due'} $near', list);
}

/// What a morning's summary counts.
final class DaySummary {
  /// Quiet all-day events and holidays, by name.
  final allDay = <String>[];
  int todos = 0, late = 0;

  /// The day's first event with a time.
  Occurrence? first;

  /// Nothing but to-dos late from days before.
  bool get onlyLate => late > 0 && todos == 0 && allDay.isEmpty && first == null;

  void starts(Occurrence o) {
    if (first == null || o.start.isBefore(first!.start)) first = o;
  }

  /// "Christmas Day · 3 to-dos, 1 late · First event at 10:30: Standup"; empty: nothing to say.
  String words({bool hideTitles = false, Clock clock = hhmm}) => [
    if (hideTitles && allDay.isNotEmpty) _count(allDay.length, 'all-day event') else ...allDay,
    if (todos > 0 || late > 0)
      [
        if (todos > 0) _count(todos, 'to-do'),
        if (late > 0) todos > 0 ? '$late late' : _count(late, 'late to-do'),
      ].join(', '),
    if (first case final o?) 'First event at ${clock(o.start)}${hideTitles ? '' : ': ${o.event.title}'}',
  ].join(' · ');
}

String _with(String words, String? more) =>
    more == null || more.trim().isEmpty ? words : '$words · ${more.trim()}';

String _count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

/// "10 minutes", "1 hour", "1 h 30 min".
String _length(int minutes) => minutes < 60
    ? _count(minutes, 'minute')
    : minutes % 60 == 0
    ? _count(minutes ~/ 60, 'hour')
    : '${minutes ~/ 60} h ${minutes % 60} min';
