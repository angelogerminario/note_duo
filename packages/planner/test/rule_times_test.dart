// Rules from outside (a shared vault, a subscribed calendar) that never end or never fall on a day:
// each is over at once, and the usual ones give what the rrule package gives.
import 'package:planner/planner.dart';
import 'package:planner/src/rule_times.dart';
import 'package:test/test.dart';

void main() {
  final start = DateTime.utc(2026, 11, 3, 9, 30);

  test('the usual rules give the times the package gives', () {
    for (final rule in [
      'FREQ=DAILY',
      'FREQ=DAILY;INTERVAL=3',
      'FREQ=DAILY;BYHOUR=8,17',
      'FREQ=DAILY;BYMONTH=2;BYMONTHDAY=29',
      'FREQ=WEEKLY',
      'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH',
      'FREQ=WEEKLY;BYDAY=TU;COUNT=6',
      'FREQ=MONTHLY',
      'FREQ=MONTHLY;BYDAY=2TU',
      'FREQ=MONTHLY;BYDAY=-1FR;UNTIL=20271231T000000Z',
      'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1',
      'FREQ=MONTHLY;BYMONTHDAY=31',
      'FREQ=YEARLY',
      'FREQ=YEARLY;INTERVAL=4',
      'FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=29',
      'FREQ=YEARLY;BYDAY=1MO;BYMONTH=9',
      'FREQ=YEARLY;BYYEARDAY=100,200',
      'FREQ=YEARLY;BYWEEKNO=20;BYDAY=MO',
      'FREQ=HOURLY',
      'FREQ=HOURLY;INTERVAL=6;COUNT=10',
      'FREQ=HOURLY;BYHOUR=9,10,11',
      'FREQ=MINUTELY;INTERVAL=90',
    ]) {
      final r = readRecurrence(rule)!;
      expect(ruleTimes(r, start).take(25), r.getInstances(start: start).take(25), reason: rule);
    }
  });

  test('a rule no day fits, or with more times than anyone needs, is over soon', () {
    final clock = Stopwatch()..start();
    for (final rule in [
      'FREQ=DAILY;BYMONTH=2;BYMONTHDAY=30',
      'FREQ=WEEKLY;BYMONTH=2;BYMONTHDAY=30',
      'FREQ=MONTHLY;BYMONTH=2;BYMONTHDAY=30',
      'FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=30',
      'FREQ=HOURLY;BYMONTH=2;BYMONTHDAY=30',
      'FREQ=HOURLY;INTERVAL=24;BYHOUR=5',
      'FREQ=SECONDLY;BYMONTH=2;BYMONTHDAY=30',
      'FREQ=SECONDLY;INTERVAL=86400;BYSECOND=1',
      'FREQ=SECONDLY;COUNT=99999999999',
      'FREQ=DAILY;INTERVAL=9223372036854775807',
    ]) {
      final days = RuleDays.parse(rule);
      expect(days?.contains(start, DateTime(2199, 1, 1)) ?? false, isFalse, reason: rule);
    }
    expect(clock.elapsed, lessThan(const Duration(seconds: 5)));
    expect(RuleDays.parse('FREQ=DAILY;INTERVAL=0'), isNull);
    expect(RuleDays.parse('FREQ=DAILY;COUNT=0'), isNull);
  });

  test('an hourly rule falls on each day its other parts allow', () {
    final first = DateTime(2026, 11, 3, 9, 30);
    final all = RuleDays.parse('FREQ=SECONDLY')!, tuesdays = RuleDays.parse('FREQ=HOURLY;BYDAY=TU')!;
    expect(all.contains(first, DateTime(2031, 5, 5)), isTrue);
    expect(tuesdays.contains(first, DateTime(2026, 11, 10)), isTrue);
    expect(tuesdays.contains(first, DateTime(2026, 11, 11)), isFalse);
  });

  test('an event of thousands of years shows without counting its days', () {
    CalEvent event(Repeat repeat) => CalEvent(
      id: 'a',
      calendar: 'c',
      title: 'Long',
      start: DateTime(1),
      end: DateTime(9000),
      allDay: true,
      repeat: repeat,
    );
    final clock = Stopwatch()..start();
    for (var i = 0; i < 500; i++) {
      expect(event(Repeat.never).on(DateTime(2026, 11, 3))?.start, DateTime(1));
      expect(event(Repeat.yearly).on(DateTime(2026, 11, 3)), isNotNull);
    }
    expect(event(Repeat.never).on(DateTime(9001)), isNull);
    expect(clock.elapsed, lessThan(const Duration(seconds: 3)));
  });

  test('a line break in a link starts no line of its own', () {
    final text = icsNewEvent(
      CalEvent(
        id: 'a',
        calendar: 'c',
        title: 'Lunch',
        start: DateTime(2026, 11, 3, 12),
        end: DateTime(2026, 11, 3, 13),
        link: 'https://example.com/\r\nATTACH:file:///etc/hosts',
      ),
      uid: 'u',
      now: DateTime.utc(2026, 11, 1),
    );
    expect(text.split('\r\n').where((l) => l.startsWith('ATTACH')), isEmpty);
    expect(text, contains('URL:https://example.com/'));
  });
}
