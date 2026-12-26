import 'days.dart';
import 'event.dart';
import 'todo_file.dart';

// The calendar's search: the events and to-dos whose words have the query, case left out.

/// What [query] finds: each event once, at its next time from [today] (within 120 days), else
/// its last (within 60 days before), by start; then the to-dos.
({List<Occurrence> events, List<Todo> todos}) searchPlanner(
  String query,
  Iterable<CalEvent> events,
  Iterable<Todo> todos,
  DateTime today,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return (events: const [], todos: const []);
  bool has(String? s) => s != null && s.toLowerCase().contains(q);
  final day0 = dayOnly(today);
  final found = <Occurrence>[];
  for (final e in events) {
    if (!has(e.title) && !has(e.location) && !has(e.notes)) continue;
    Occurrence? next, last;
    for (var i = -60; i <= 120 && next == null; i++) {
      final d = addDays(day0, i);
      final o = e.on(d);
      if (o == null || !sameDay(o.start, d)) continue;
      i >= 0 ? next = o : last = o;
    }
    if ((next ?? last) case final o?) found.add(o);
  }
  found.sort((a, b) => a.start.compareTo(b.start));
  return (
    events: found,
    todos: [
      for (final t in todos)
        if (has(t.title) || has(t.place) || has(t.notes)) t,
    ],
  );
}
