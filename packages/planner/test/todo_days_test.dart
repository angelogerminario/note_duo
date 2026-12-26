// The to-dos by day (Upcoming, the calendar's days and list) and quick entries.
import 'package:obsidian_md/obsidian_md.dart' show LocalDate, TaskPriority;
import 'package:planner/mock_planner.dart';
import 'package:planner/planner.dart';
import 'package:test/test.dart';

void main() {
  final today = DateTime(2026, 11, 27); // a Friday

  test('Upcoming: the late ones, each day from today, then those without a day', () {
    final groups = upcomingGroups(TodoFile(mockTodo(today)).all, today);
    expect(
      [for (final g in groups) '${g.title}: ${g.items.length}'],
      [
        'Late: 1',
        'Today: 2',
        'Tomorrow: 2',
        'Sunday: 1',
        'Monday: 1',
        'Tuesday: 1',
        'Sun 6 Dec: 1',
        'No Date: 7',
      ],
    );
    expect(groups.first.late, isTrue);
    expect(groups[1].items.map((t) => t.title), ['Book the car’s service', 'Answer the landlord']);
  });

  final file = TodoFile(
    '## A\n\n'
    '- [ ] Late 📅 2026-11-25\n'
    '- [ ] Today 📅 2026-11-27\n'
    '- [ ] Tomorrow 📅 2026-11-28\n'
    '- [x] Ticked 📅 2026-11-20 ✅ 2026-11-26\n'
    '- [ ] Someday\n',
  );

  test('one not done comes along to today, off its own day', () {
    expect(todosOn(file.all, today, today).map((t) => t.title), ['Late', 'Today']);
    expect(todosOn(file.all, DateTime(2026, 11, 25), today), isEmpty);
    expect(todosOn(file.all, DateTime(2026, 11, 28), today).map((t) => t.title), ['Tomorrow']);
    expect(todosOn(file.all, DateTime(2026, 11, 26), today).map((t) => t.title), ['Ticked']);
  });

  test("the calendar's list by when", () {
    expect(todoGroups(file.all, today).map((g) => '${g.title}: ${g.items.map((t) => t.title).join(', ')}'), [
      'Expired: Late',
      'Today: Today',
      'Tomorrow: Tomorrow',
      'Someday: Someday',
      'Done: Ticked',
    ]);
  });

  test('quick entries: the day and the priority from the words at the end', () {
    expect(parseQuickAdd('Call mum tomorrow', today), (
      title: 'Call mum',
      due: const LocalDate(2026, 11, 28),
      priority: TaskPriority.normal,
    ));
    expect(parseQuickAdd('Dentist on mon', today).due, const LocalDate(2026, 11, 30));
    expect(parseQuickAdd('Dentist on mon', today).title, 'Dentist');
    expect(parseQuickAdd('Pay rent friday', today).due, const LocalDate(2026, 12, 4), reason: 'the next one');
    expect(parseQuickAdd('Plan next week', today).due, const LocalDate(2026, 11, 30));
    expect(parseQuickAdd('Taxes!', today), (title: 'Taxes', due: null, priority: TaskPriority.high));
    expect(parseQuickAdd('Taxes friday!!', today), (
      title: 'Taxes',
      due: const LocalDate(2026, 12, 4),
      priority: TaskPriority.highest,
    ));
    expect(parseQuickAdd('Taxes !!', today).priority, TaskPriority.highest);
    expect(parseQuickAdd('Buy a monitor', today).due, isNull, reason: '"monitor" is not a day');
  });

  test("days' headings", () {
    expect([0, 1, 2, 6, 7, -1].map((d) => dayTitle(addDays(today, d), today)), [
      'Today',
      'Tomorrow',
      'Sunday',
      'Thursday',
      'Fri 4 Dec',
      'Thu 26 Nov',
    ]);
    expect([0, 1, -1, 3, 7, -2].map((d) => dayWords(addDays(today, d), today)), [
      'Today',
      'Tomorrow',
      'Yesterday',
      'Mon',
      '4 Dec',
      '25 Nov',
    ]);
    expect(longDay(today), 'Friday 27 November');
    expect(longDay(DateTime(2027, 1, 1), thisYear: 2026), 'Friday 1 January 2027');
  });
}
