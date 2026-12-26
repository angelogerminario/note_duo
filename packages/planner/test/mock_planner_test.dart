// The mock vault's To-do and Calendar files: they read back as written.
import 'package:planner/mock_planner.dart';
import 'package:planner/planner.dart';
import 'package:test/test.dart';

void main() {
  final today = DateTime(2026, 11, 27);
  final files = mockPlannerFiles(today);

  test('To-do.md, the calendars and their notes', () {
    expect(TodoFile(files['To-do.md']!).lists, hasLength(4));
    expect(files.keys.where((p) => p.endsWith('.noteduo-folder.json')), hasLength(mockCalendars.length));
    final events = [
      for (final MapEntry(:key, :value) in files.entries)
        if (calendarOf(key) case final c?) readEvent(value, path: key, calendar: c),
    ];
    expect(events, everyElement(isNotNull));
    expect(events.length, mockEvents(today).length + 1, reason: "and Design review's day of its own");
    expect(files.keys, contains('Events/Personal/(Every M,R) Gym.md'));
    expect(
      files.keys,
      contains('Events/Work/(Every 2 weeks on Thursday) 11 with Dana.md'),
      reason: '1:1 without its colon',
    );
  });

  test('every event reads back with the properties it was written with', () {
    for (final e in mockEvents(today)) {
      final path = eventPath(e, {});
      final back = readEvent(eventNote(e), path: path, calendar: e.calendar)!;
      expect(eventProperties(back), eventProperties(e), reason: e.title);
      expect(back.on(e.start)?.start, e.start, reason: e.title);
    }
  });

  test("Design review's Wednesday: skipped by the series, a note of its own at 16:00", () {
    final series = files.entries.firstWhere(
      (f) => f.key.contains('Design review') && f.key.contains('(Every'),
    );
    final e = readEvent(series.value, path: series.key, calendar: 'Events/Work')!;
    final wednesday = DateTime(2026, 11, 25);
    expect(e.noteType, 'rrule');
    expect(e.on(wednesday), isNull);
    final alone = files.entries.firstWhere((f) => f.key.startsWith('Events/Work/2026-11-25 Design review'));
    final moved = readEvent(alone.value, path: alone.key, calendar: 'Events/Work')!;
    expect((moved.start, moved.series), (DateTime(2026, 11, 25, 16), series.key));
  });

  test('search: each event once, at its next time, else its last; the to-dos', () {
    final events = mockEvents(today);
    final found = searchPlanner('gym', events, const [], today);
    expect(found.events.single.start, DateTime(2026, 11, 30, 18), reason: 'the next Monday');
    expect(searchPlanner('haircut', events, const [], today).events.single.start, DateTime(2026, 11, 25, 17));
    final todos = TodoFile(mockTodo(today)).all;
    expect(searchPlanner('mill street', events, todos, today).todos.single.title, 'Pick up the parcel');
    expect(searchPlanner('Mill Street 18', events, todos, today).events.single.event.title, 'Lunch with Sam');
    expect(searchPlanner('  ', events, todos, today).events, isEmpty);
  });
}
