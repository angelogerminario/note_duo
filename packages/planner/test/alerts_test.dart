// What notifies and when (internal 1289): the levels, the reminders, the to-dos, the morning's
// summary, the words.
import 'package:obsidian_md/obsidian_md.dart' show LocalDate;
import 'package:planner/planner.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime(2026, 12, 17, 8); // a Thursday, before the morning's 9:00
  DateTime at(int day, [int hour = 0, int minute = 0]) => DateTime(2026, 12, day, hour, minute);

  CalEvent timed(
    String title,
    DateTime start, {
    int? reminder = 10,
    Urgency? urgency,
    Repeat repeat = Repeat.never,
    String? location,
  }) => CalEvent(
    id: 'Events/Work/$title.md',
    calendar: 'Events/Work',
    title: title,
    start: start,
    end: start.add(const Duration(minutes: 45)),
    reminder: reminder,
    urgency: urgency,
    repeat: repeat,
    location: location,
  );
  CalEvent allDay(String title, DateTime day, {DateTime? last, int? reminder, Urgency? urgency}) => CalEvent(
    id: 'Events/Work/$title.md',
    calendar: 'Events/Work',
    title: title,
    start: day,
    end: last ?? day,
    allDay: true,
    reminder: reminder,
    urgency: urgency,
  );

  List<PlannedAlert> plan({
    List<CalEvent> events = const [],
    String todos = '',
    Urgency? level,
    Urgency? usual,
    Urgency? listLevel,
    bool keepsReminders = true,
    AlertOptions options = const AlertOptions(summary: false),
    DateTime? from,
    int most = 60,
  }) => planAlerts(
    now: from ?? now,
    calendars: [AlertCalendar(events, level: level, usual: usual, keepsReminders: keepsReminders)],
    lists: [for (final l in TodoFile(todos).lists) (title: l.title, todos: l.items, level: listLevel)],
    options: options,
    most: most,
  );
  String said(PlannedAlert a) => '${isoDay(a.at)} ${hhmm(a.at)} ${a.urgency.name} | ${a.title} | ${a.body}';

  group('events', () {
    test('with a time: urgent, its minutes before it starts', () {
      final alerts = plan(events: [timed('Dentist', at(17, 9, 30), location: 'Mill Street 12')]);
      expect(alerts.map(said), ['2026-12-17 09:20 urgent | Dentist | In 10 minutes, at 09:30 · Mill Street 12']);
      expect(
        (alerts.single.kind, alerts.single.id, alerts.single.day),
        (AlertKind.event, 'Events/Work/Dentist.md', at(17)),
      );
    });

    test('with none, gone by or begun: nothing', () {
      expect(plan(events: [timed('A', at(17, 9), reminder: null)]), isEmpty);
      expect(plan(events: [timed('A', at(17, 8, 5))]), isEmpty, reason: 'its reminder was at 7:55');
      expect(plan(events: [timed('A', at(16, 8))]), isEmpty);
    });

    test('all day: normal, in the morning of its first day', () {
      expect(plan(events: [allDay('Fair', at(18), last: at(20))]).map(said), [
        '2026-12-18 09:00 normal | Fair | Today, until Sun 20 Dec',
      ]);
      expect(plan(events: [allDay('Fair', at(20), reminder: 1440)]).map(said), [
        '2026-12-19 09:00 normal | Fair | Tomorrow',
      ]);
      // An account's "15 hours before": nine in the morning of the day before.
      expect(plan(events: [allDay('Fair', at(20), reminder: 900)]).single.at, at(19, 9));
      expect(
        plan(
          events: [allDay('Fair', at(20))],
          options: const AlertOptions(summary: false, morning: 7 * 60 + 15),
        ).single.at,
        at(20, 7, 15),
      );
    });

    test('the event’s own urgency, then its calendar’s, then the usual', () {
      final e = timed('A', at(18, 9));
      Urgency? of(CalEvent e, {Urgency? level, Urgency? usual}) =>
          plan(events: [e], level: level, usual: usual).firstOrNull?.urgency;
      expect(of(e), Urgency.urgent);
      expect(of(e, level: Urgency.normal), Urgency.normal);
      expect(of(e, level: Urgency.off), isNull);
      expect(of(e, usual: Urgency.off), isNull, reason: 'the phone’s own calendars until a level is picked');
      expect(of(e, level: Urgency.quiet, usual: Urgency.off), Urgency.quiet);
      expect(of(e.copyWith(urgency: Urgency.urgent), level: Urgency.off), Urgency.urgent);
      expect(of(e.copyWith(urgency: Urgency.off)), isNull);
      expect(of(allDay('B', at(18), urgency: Urgency.urgent)), Urgency.urgent);
    });

    test('a repeating one notifies each time, but the days it skips', () {
      final standup = timed('Standup', at(1, 9, 30), repeat: Repeat.weekdays).copyWith(skipped: {at(18)});
      final days = plan(events: [standup]).map((a) => a.at.day).take(4);
      expect(days, [17, 21, 22, 23]);
    });

    test('a subscription’s take the usual reminder once it notifies', () {
      final lecture = timed('Lecture', at(18, 11), reminder: null);
      expect(plan(events: [lecture], usual: Urgency.quiet, keepsReminders: false), isEmpty);
      expect(plan(events: [lecture], level: Urgency.normal, keepsReminders: false).map(said), [
        '2026-12-18 10:50 normal | Lecture | In 10 minutes, at 11:00',
      ]);
    });

    test('the words of other reminders', () {
      String body(int minutes) => plan(events: [timed('A', at(20, 9, 30), reminder: minutes)]).single.body;
      expect(body(0), 'Now, until 10:15');
      expect(body(1), 'In 1 minute, at 09:30');
      expect(body(60), 'In 1 hour, at 09:30');
      expect(body(90), 'In 1 h 30 min, at 09:30');
      expect(body(1440), 'Tomorrow at 09:30');
      expect(body(2 * 1440), 'Sun 20 Dec at 09:30');
    });
  });

  group('to-dos', () {
    test('a reminder comes at its time, heard whatever the flag; urgent with 🔺', () {
      const text =
          '## Home\n\n- [ ] Plants ⏰ 2026-12-17 18:00\n- [ ] Rent ⏰ 2026-12-17 18:30 📅 2026-12-18 🔺\n'
          '- [x] Done ⏰ 2026-12-17 18:00 ✅ 2026-12-17\n- [ ] Morning ⏰ 2026-12-18\n';
      expect(plan(todos: text).map(said), [
        '2026-12-17 18:00 normal | Plants | Home',
        '2026-12-17 18:30 urgent | Rent | Due tomorrow · Home',
        '2026-12-18 09:00 normal | Morning | Home',
      ]);
    });

    test('flagged with a day and no time: that morning; the others only in the summary', () {
      const text = '## Home\n\n- [ ] Plants 📅 2026-12-18\n- [ ] Rent 📅 2026-12-18 ⏫\n- [ ] Some day ⏫\n';
      expect(plan(todos: text).map(said), ['2026-12-18 09:00 normal | Rent | Due today · Home']);
    });

    test('a list’s own level: off for all of it, louder for the quiet ones', () {
      const text = '## Home\n\n- [ ] Plants 📅 2026-12-18\n- [ ] Rent 📅 2026-12-18 🔺\n';
      expect(plan(todos: text, listLevel: Urgency.off), isEmpty);
      expect(plan(todos: text, listLevel: Urgency.normal).map((a) => (a.title, a.urgency)), [
        ('Rent', Urgency.urgent),
        ('Plants', Urgency.normal),
      ]);
    });
  });

  group('the morning’s summary', () {
    const options = AlertOptions();

    test('the quiet day: holidays, to-dos, the late ones, the first event', () {
      final alerts = plan(
        events: [
          allDay('Christmas Day', at(18), urgency: Urgency.quiet),
          timed('Standup', at(18, 10, 30)),
          timed('Lunch', at(18, 12)),
          timed('Night shift', at(18, 2)),
        ],
        todos:
            '## Home\n\n- [ ] A 📅 2026-12-17\n- [ ] B 📅 2026-12-18\n- [ ] C 📅 2026-12-18\n- [ ] D 📅 2026-12-18 ⏫\n',
        options: options,
      ).where((a) => a.kind == AlertKind.day);
      expect(alerts.map(said).take(3), [
        '2026-12-17 09:00 quiet | Today, Thu 17 Dec | 1 to-do',
        '2026-12-18 09:00 quiet | Today, Fri 18 Dec | Christmas Day · 2 to-dos, 1 late · First event at 10:30: Standup',
        '2026-12-19 09:00 quiet | Today, Sat 19 Dec | 4 late to-dos',
      ]);
    });

    test('nothing to say: none; off: none; today’s gone by: from tomorrow', () {
      expect(plan(options: options), isEmpty);
      const text = '## Home\n\n- [ ] A 📅 2026-12-17\n';
      expect(plan(todos: text), isEmpty);
      expect(plan(todos: text, options: options, from: at(17, 9)).first.at, at(18, 9));
    });

    test('late to-dos alone are said for a week, then only beside something else', () {
      final alerts = plan(
        events: [timed('Dentist', at(30, 11), reminder: null)],
        todos: '## Home\n\n- [ ] A 📅 2026-12-10\n',
        options: options,
      );
      expect([for (final a in alerts) a.day.day], [17, 18, 19, 20, 21, 22, 23, 24, 30]);
      expect(alerts.last.body, '1 late to-do · First event at 11:00: Dentist');
    });
  });

  test('a to-do’s first reminder: the morning of its day when still to come, else the next hour', () {
    expect(firstReminder(at(17, 14, 20)), (day: const LocalDate(2026, 12, 17), minutes: 15 * 60));
    expect(firstReminder(at(17, 23, 20)), (day: const LocalDate(2026, 12, 18), minutes: 0));
    const friday = LocalDate(2026, 12, 18);
    expect(firstReminder(at(17, 14), due: friday, morning: 450), (day: friday, minutes: 450));
    expect(firstReminder(at(18, 14), due: friday), (day: friday, minutes: 15 * 60));
  });

  test('a locked vault’s say no names', () {
    final alerts = plan(
      events: [
        timed('Secret', at(17, 9, 30), location: 'Somewhere'),
        allDay('Secret day', at(17), urgency: Urgency.quiet),
      ],
      todos: '## Private\n\n- [ ] Secret thing ⏰ 2026-12-17 10:00\n',
      options: const AlertOptions(hideTitles: true),
    );
    expect(alerts.map(said), [
      '2026-12-17 09:00 quiet | Today, Thu 17 Dec | 1 all-day event · First event at 09:30',
      '2026-12-17 09:20 urgent | Event | In 10 minutes, at 09:30',
      '2026-12-17 10:00 normal | To-do | Reminder',
    ]);
  });

  test('the nearest only, the urgent first at the same time', () {
    final daily = timed('Pills', at(1, 9), reminder: 0, repeat: Repeat.daily);
    final alerts = plan(events: [daily, allDay('Fair', at(17))], most: 5);
    expect(alerts, hasLength(5));
    expect(alerts.take(2).map((a) => a.title), ['Pills', 'Fair']);
    expect(plan(events: [daily]).last.at.isBefore(DateTime(2027, 1, 17)), isTrue);
  });

  test('the same plan twice is equal, its keys its own', () {
    final events = [timed('A', at(18, 9)), timed('B', at(18, 9), repeat: Repeat.daily)];
    final alerts = plan(events: events);
    expect(alerts, plan(events: events));
    expect({for (final a in alerts) a.key}, hasLength(alerts.length));
  });
}
