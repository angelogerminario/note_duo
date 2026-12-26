// Repeats, and the rules read from notes (the editor's repeats, a week's days, rules of
// their own through the rrule package).
import 'package:planner/planner.dart';
import 'package:test/test.dart';

void main() {
  CalEvent ev(Repeat r, {DateTime? start, Duration length = const Duration(hours: 1)}) {
    final s = start ?? DateTime(2026, 11, 3, 18, 30); // a Tuesday
    return CalEvent(id: 'x', calendar: 'c', title: 'Class', start: s, end: s.add(length), repeat: r);
  }

  test('weekly, every two weeks, weekdays, monthly, yearly', () {
    expect(ev(Repeat.weekly).on(DateTime(2026, 11, 24))?.start, DateTime(2026, 11, 24, 18, 30));
    expect(ev(Repeat.weekly).on(DateTime(2026, 11, 25)), isNull);
    expect(ev(Repeat.weekly).on(DateTime(2026, 10, 27)), isNull, reason: 'not before its start');
    expect(ev(Repeat.biweekly).on(DateTime(2026, 11, 17)), isNotNull);
    expect(ev(Repeat.biweekly).on(DateTime(2026, 11, 24)), isNull);
    expect(ev(Repeat.weekdays).on(DateTime(2026, 11, 27)), isNotNull);
    expect(ev(Repeat.weekdays).on(DateTime(2026, 11, 28)), isNull);
    expect(ev(Repeat.monthly).on(DateTime(2026, 12, 3)), isNotNull);
    expect(ev(Repeat.yearly).on(DateTime(2027, 11, 3)), isNotNull);
    expect(ev(Repeat.yearly).on(DateTime(2027, 12, 3)), isNull);
    // The 31st's monthly skips the months without one (as RFC 5545's BYMONTHDAY=31).
    expect(ev(Repeat.monthly, start: DateTime(2026, 1, 31, 9)).on(DateTime(2026, 2, 28)), isNull);
    expect(ev(Repeat.monthly, start: DateTime(2026, 1, 31, 9)).on(DateTime(2026, 3, 31)), isNotNull);
  });

  test('until and the days skipped', () {
    final e = ev(Repeat.weekly).copyWith(until: DateTime(2026, 11, 17), skipped: {DateTime(2026, 11, 10)});
    expect(e.on(DateTime(2026, 11, 10)), isNull);
    expect(e.on(DateTime(2026, 11, 17)), isNotNull);
    expect(e.on(DateTime(2026, 11, 24)), isNull);
  });

  test('a time past midnight and an all-day one over days touch each of their days', () {
    final party = ev(Repeat.never, start: DateTime(2026, 12, 31, 22), length: const Duration(hours: 4));
    expect(party.on(DateTime(2026, 12, 31)), isNotNull);
    expect(party.on(DateTime(2027, 1, 1))?.start, DateTime(2026, 12, 31, 22));
    expect(party.on(DateTime(2027, 1, 2)), isNull);
    final trip = CalEvent(
      id: 't',
      calendar: 'c',
      title: 'Lisbon',
      start: DateTime(2026, 12, 7),
      end: DateTime(2026, 12, 11),
      allDay: true,
    );
    expect(
      [for (var d = 6; d <= 12; d++) trip.on(DateTime(2026, 12, d)) != null],
      [
        false, true, true, true, true, true, false, //
      ],
    );
    expect(trip.between(DateTime(2026, 12, 1), DateTime(2026, 12, 31)), hasLength(1));
  });

  test("a week's days, and a rule of its own", () {
    final gym = ev(Repeat.custom, start: DateTime(2026, 11, 2, 18)).copyWith(days: {1, 4});
    expect(
      [for (var d = 2; d <= 8; d++) gym.on(DateTime(2026, 11, d)) != null],
      [
        true, false, false, true, false, false, false, //
      ],
    );
    expect(gym.repeatLabel, 'Every Mon, Thu');
    // The second Tuesday of each month, from 10 November 2026.
    final club = ev(
      Repeat.custom,
      start: DateTime(2026, 11, 10, 19),
    ).copyWith(rule: 'FREQ=MONTHLY;BYDAY=2TU');
    expect(club.on(DateTime(2026, 12, 8)), isNotNull);
    expect(club.on(DateTime(2026, 12, 15)), isNull);
    expect(club.on(DateTime(2027, 1, 12))?.start, DateTime(2027, 1, 12, 19));
    final three = ev(Repeat.custom).copyWith(rule: 'FREQ=WEEKLY;COUNT=3');
    expect(
      [for (var w = 0; w < 4; w++) three.on(DateTime(2026, 11, 3 + 7 * w)) != null],
      [true, true, true, false],
    );
  });

  test("rules read as the editor's repeats when they are one", () {
    final tuesday = DateTime(2026, 11, 3, 9);
    RuleRead? read(String rule) => readRule(rule, tuesday);
    expect(read('FREQ=DAILY')?.repeat, Repeat.daily);
    expect(read('FREQ=WEEKLY')?.repeat, Repeat.weekly);
    expect(read('FREQ=WEEKLY;BYDAY=TU')?.repeat, Repeat.weekly);
    expect(read('RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=TU')?.repeat, Repeat.biweekly);
    expect(read('FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR')?.repeat, Repeat.weekdays);
    expect(read('FREQ=MONTHLY;BYMONTHDAY=3')?.repeat, Repeat.monthly);
    expect(read('FREQ=YEARLY;BYMONTH=11;BYMONTHDAY=3')?.repeat, Repeat.yearly);
    expect(read('FREQ=WEEKLY;BYDAY=TU;UNTIL=20270630')?.until, DateTime(2027, 6, 30));
    final days = read('FREQ=WEEKLY;BYDAY=TU,TH')!;
    expect((days.repeat, days.rule), (Repeat.custom, null));
    expect(days.days, {2, 4});
    final own = read('DTSTART:20261103T090000Z\nRRULE:FREQ=MONTHLY;BYDAY=1TU;COUNT=6')!;
    expect((own.repeat, own.rule), (Repeat.custom, 'FREQ=MONTHLY;BYDAY=1TU;COUNT=6'));
    expect(read('FREQ=SOMETIMES'), isNull);
    expect(read('not a rule'), isNull);
  });

  test('the rules written for the repeats', () {
    final tuesday = DateTime(2026, 11, 3, 9);
    expect(ruleFor(Repeat.biweekly, tuesday), 'FREQ=WEEKLY;INTERVAL=2;BYDAY=TU');
    expect(
      ruleFor(Repeat.monthly, tuesday, until: DateTime(2027, 6, 30)),
      'FREQ=MONTHLY;BYMONTHDAY=3;UNTIL=20270630',
    );
    expect(ruleFor(Repeat.yearly, tuesday), 'FREQ=YEARLY;BYMONTH=11;BYMONTHDAY=3');
    expect(ruleFor(Repeat.custom, tuesday, days: {2, 4}), 'FREQ=WEEKLY;BYDAY=TU,TH');
    for (final r in [
      Repeat.daily,
      Repeat.weekdays,
      Repeat.weekly,
      Repeat.biweekly,
      Repeat.monthly,
      Repeat.yearly,
    ]) {
      expect(readRule(ruleFor(r, tuesday), tuesday)?.repeat, r, reason: '$r');
    }
  });

  test('labels and days', () {
    expect(Repeat.monthly.label(DateTime(2026, 11, 22)), 'Every month on the 22nd');
    expect(Repeat.monthly.label(DateTime(2026, 11, 12)), 'Every month on the 12th');
    expect(monthAway(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
    expect(mondayOf(DateTime(2026, 11, 27)), DateTime(2026, 11, 23));
    expect([0, 10, 60, 90, 120, 1440].map(reminderLabel), [
      'At the start',
      '10 minutes before',
      '1 hour before',
      '1 h 30 min before',
      '2 hours before',
      '1 day before',
    ]);
    expect(
      [weekdayLetter(7), weekdayLetter(4), weekdayOfLetter('R'), weekdayOfLetter('U')],
      ['U', 'R', 4, 7],
    );
    expect(
      [parseTime('09:30'), parseTime('9:05 pm'), parseTime('12:00 AM'), parseTime('25:00')],
      [570, 1265, 0, null],
    );
  });
}
