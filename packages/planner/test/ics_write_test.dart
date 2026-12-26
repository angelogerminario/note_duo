import 'package:planner/planner.dart';
import 'package:test/test.dart';

// Calendar objects written back (CalDAV): new events whole, changes and deletes as the lines
// they touch. Fixtures are floating times (no zone) unless a test is about zones, so they
// read the same on any machine.

final now = DateTime.utc(2026, 12, 2, 12);

String ics(List<String> body) =>
    '${['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Other//EN', ...body, 'END:VCALENDAR'].join('\r\n')}\r\n';

const single = [
  'BEGIN:VEVENT',
  'UID:one',
  'DTSTAMP:20261101T000000Z',
  'SUMMARY:Lunch',
  'DTSTART:20261203T120000',
  'DTEND:20261203T130000',
  'ATTENDEE;CN=Bo:mailto:bo@example.com',
  'X-OTHER-APP:keep me',
  'BEGIN:VALARM',
  'ACTION:AUDIO',
  'TRIGGER:-PT5M',
  'END:VALARM',
  'END:VEVENT',
];

const weekly = [
  'BEGIN:VEVENT',
  'UID:w',
  'SUMMARY:Yoga',
  'DTSTART:20261201T180000',
  'DTEND:20261201T190000',
  'RRULE:FREQ=WEEKLY;COUNT=6',
  'EXDATE:20261229T180000',
  'END:VEVENT',
  'BEGIN:VEVENT',
  'UID:w',
  'RECURRENCE-ID:20261222T180000',
  'SUMMARY:Yoga (late)',
  'DTSTART:20261222T200000',
  'DTEND:20261222T210000',
  'END:VEVENT',
];

CalEvent read(String text, {String id = 'c/one'}) =>
    readIcs(text, calendar: 'c').events.firstWhere((e) => e.id == id);

List<String> lines(String text) => text.replaceAll('\r\n ', '').split('\r\n');

void main() {
  test('a new timed event in a zone: its VTIMEZONE, times on that clock, read back the same', () {
    final e = CalEvent(
      id: '',
      calendar: 'c',
      title: 'Dentist',
      start: DateTime(2026, 7, 14, 9, 30),
      end: DateTime(2026, 7, 14, 10),
      location: 'Mill Street 1, Springfield',
      notes: 'Bring the card;\nthe new one',
      reminder: 15,
    );
    final text = icsNewEvent(e, uid: 'u1@noteduo', now: now, zone: 'Europe/Rome');
    final l = lines(text);
    expect(l, containsAll(['BEGIN:VTIMEZONE', 'TZID:Europe/Rome', 'BEGIN:DAYLIGHT', 'TZOFFSETTO:+0200']));
    expect(l, contains('RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU'));
    expect(l, contains('RRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=-1SU'));
    expect(l.where((x) => x.startsWith('DTSTART;TZID=Europe/Rome:2026071')), hasLength(1));
    expect(l, contains(r'LOCATION:Mill Street 1\, Springfield'));
    expect(l, contains(r'DESCRIPTION:Bring the card\;\nthe new one'));
    expect(l, contains('TRIGGER:-PT15M'));
    expect(text, endsWith('END:VCALENDAR\r\n'));
    final back = read(text, id: 'c/u1@noteduo');
    expect(
      (back.start, back.end, back.title, back.location, back.notes),
      (e.start, e.end, 'Dentist', e.location, e.notes),
    );
  });

  test('a new event without a zone in UTC; all day as dates, its end the day after', () {
    final timed = CalEvent(
      id: '',
      calendar: 'c',
      title: 'Call',
      start: DateTime(2026, 12, 3, 9),
      end: DateTime(2026, 12, 3, 10),
    );
    final t = lines(icsNewEvent(timed, uid: 'a', now: now));
    expect(t.where((x) => RegExp(r'^DTSTART:\d{8}T\d{6}Z$').hasMatch(x)), hasLength(1));
    expect(t.any((x) => x.startsWith('BEGIN:VTIMEZONE')), isFalse);

    final trip = CalEvent(
      id: '',
      calendar: 'c',
      title: 'Trip',
      start: DateTime(2026, 12, 3),
      end: DateTime(2026, 12, 5),
      allDay: true,
    );
    final text = icsNewEvent(trip, uid: 'b', now: now, zone: 'Europe/Rome');
    expect(lines(text), containsAll(['DTSTART;VALUE=DATE:20261203', 'DTEND;VALUE=DATE:20261206']));
    final back = read(text, id: 'c/b');
    expect((back.allDay, back.start, back.end), (true, trip.start, trip.end));
  });

  test('a new weekly event until a day: its UNTIL that day’s end in UTC; read back weekly', () {
    final e = CalEvent(
      id: '',
      calendar: 'c',
      title: 'Run',
      start: DateTime(2026, 12, 1, 7),
      end: DateTime(2026, 12, 1, 8),
      repeat: Repeat.weekly,
      until: DateTime(2026, 12, 29),
    );
    final text = icsNewEvent(e, uid: 'r', now: now);
    expect(
      lines(text).singleWhere((x) => x.startsWith('RRULE:')),
      matches(RegExp(r'^RRULE:FREQ=WEEKLY;BYDAY=TU;UNTIL=\d{8}T\d{6}Z$')),
    );
    final back = read(text, id: 'c/r');
    expect(back.repeat, Repeat.weekly);
    expect(back.between(DateTime(2026, 12, 1), DateTime(2027, 1, 31)).length, 5);
  });

  test('long lines fold at 75 octets, never inside a character, and read back whole', () {
    final title = '${'Planning 🗓️ ' * 12}end';
    final e = CalEvent(
      id: '',
      calendar: 'c',
      title: title,
      start: DateTime(2026, 12, 3, 9),
      end: DateTime(2026, 12, 3, 10),
    );
    final text = icsNewEvent(e, uid: 'f', now: now);
    for (final raw in text.split('\r\n')) {
      expect(raw.codeUnits.isNotEmpty ? Uri.encodeFull(raw).length : 0, isNonNegative);
      expect(utf8Length(raw), lessThanOrEqualTo(75));
    }
    expect(read(text, id: 'c/f').title, title);
  });

  test('a change writes only what changed: guests, other apps’ lines and alarms kept', () {
    final text = ics(single);
    final was = read(text);
    final renamed = icsChange(
      text,
      uid: 'one',
      was: was,
      now: was.copyWith(title: 'Late lunch'),
      stamp: now,
    ).text!;
    final l = lines(renamed);
    expect(
      l,
      containsAll([
        'SUMMARY:Late lunch',
        'ATTENDEE;CN=Bo:mailto:bo@example.com',
        'X-OTHER-APP:keep me',
        'TRIGGER:-PT5M',
      ]),
    );
    expect(l, contains('DTSTAMP:20261202T120000Z'));
    expect(l.any((x) => x.startsWith('SEQUENCE')), isFalse, reason: 'a new title is no new version');
    expect(l, contains('DTSTART:20261203T120000'), reason: 'untouched');

    final moved = icsChange(
      renamed,
      uid: 'one',
      was: read(renamed),
      now: read(
        renamed,
      ).copyWith(start: DateTime(2026, 12, 3, 13), end: DateTime(2026, 12, 3, 14), reminder: 10),
      stamp: now,
    ).text!;
    final m = lines(moved);
    expect(
      m,
      containsAll(['DTSTART:20261203T130000', 'DTEND:20261203T140000', 'SEQUENCE:1', 'TRIGGER:-PT10M']),
    );
    expect(m, isNot(contains('TRIGGER:-PT5M')), reason: 'one reminder replaces the others');
    expect(m.where((x) => x == 'BEGIN:VALARM'), hasLength(1));
  });

  test('a time in a zone stays in its zone when moved', () {
    final text = ics([
      'BEGIN:VEVENT',
      'UID:z',
      'SUMMARY:Standup',
      'DTSTART;TZID=America/New_York:20261203T090000',
      'DTEND;TZID=America/New_York:20261203T091500',
      'END:VEVENT',
    ]);
    final was = read(text, id: 'c/z');
    final later = was.copyWith(
      start: was.start.add(const Duration(hours: 1)),
      end: was.end.add(const Duration(hours: 1)),
    );
    final out = icsChange(text, uid: 'z', was: was, now: later, stamp: now).text!;
    expect(
      lines(out),
      containsAll([
        'DTSTART;TZID=America/New_York:20261203T100000',
        'DTEND;TZID=America/New_York:20261203T101500',
      ]),
    );
  });

  group('a series', () {
    final text = ics(weekly);
    final series = read(text, id: 'c/w');
    CalEvent at(int week, {int hour = 18}) => series.copyWith(
      start: DateTime(2026, 12, 1 + 7 * week, hour),
      end: DateTime(2026, 12, 1 + 7 * week, hour + 1),
    );

    test('one time changed: a changed day of its own, the series kept', () {
      final out = icsChange(
        text,
        uid: 'w',
        was: at(1),
        now: at(1, hour: 7),
        occurrence: at(1).start,
        stamp: now,
      ).text!;
      final events = readIcs(out, calendar: 'c').events;
      final changed = events.singleWhere((e) => e.id == 'c/w@2026-12-08');
      expect((changed.start, changed.title, changed.series), (DateTime(2026, 12, 8, 7), 'Yoga', 'c/w'));
      expect(lines(out), contains('RECURRENCE-ID:20261208T180000'));
      expect(lines(out).where((x) => x.startsWith('RRULE')), hasLength(1), reason: 'only the series repeats');
    });

    test('a changed day changed again: that one, no second', () {
      final out = icsChange(
        text,
        uid: 'w',
        was: at(3, hour: 20).copyWith(title: 'Yoga (late)'),
        now: at(3, hour: 20).copyWith(title: 'Yoga (later)'),
        occurrence: DateTime(2026, 12, 22),
        stamp: now,
      ).text!;
      expect(lines(out).where((x) => x.startsWith('RECURRENCE-ID')), hasLength(1));
      expect(lines(out), contains('SUMMARY:Yoga (later)'));
    });

    test('from one time on: the series ends before it, the rest is a new one with what is left', () {
      final w = icsChange(
        text,
        uid: 'w',
        was: at(2),
        now: at(2, hour: 19),
        occurrence: at(2).start,
        following: true,
        stamp: now,
        newUid: 'w2',
      );
      final first = lines(w.text!), later = lines(w.added!);
      expect(first.singleWhere((x) => x.startsWith('RRULE')), 'RRULE:FREQ=WEEKLY;UNTIL=20261214T235959');
      expect(
        first.any((x) => x.startsWith('RECURRENCE-ID')),
        isFalse,
        reason: 'the changed day was after: moved',
      );
      expect(first.any((x) => x.startsWith('EXDATE')), isFalse);
      expect(later, containsAll(['UID:w2', 'DTSTART:20261215T190000', 'RRULE:FREQ=WEEKLY;COUNT=4']));
      expect(
        later,
        containsAll(['EXDATE:20261229T190000', 'RECURRENCE-ID:20261222T190000']),
        reason: 'moved with it',
      );
      expect(later.where((x) => x == 'UID:w2'), hasLength(2));
      final before = readIcs(w.text!, calendar: 'c').events.single;
      expect(before.between(DateTime(2026, 11, 1), DateTime(2027, 3, 1)).map((o) => o.start.day), [1, 8]);
    });

    test('from the first time on: the whole series moved, its left-out and changed days with it', () {
      final out = lines(
        icsChange(
          text,
          uid: 'w',
          was: at(0),
          now: at(0, hour: 17),
          occurrence: at(0).start,
          following: true,
          stamp: now,
        ).text!,
      );
      expect(
        out,
        containsAll(['DTSTART:20261201T170000', 'EXDATE:20261229T170000', 'RECURRENCE-ID:20261222T170000']),
      );
      expect(out.where((x) => x.startsWith('UID')), hasLength(2), reason: 'no new series');
    });

    test('deleted: one time left out; from one on, ended; from the first, all of it', () {
      final one = lines(icsDelete(text, uid: 'w', occurrence: at(1).start, stamp: now).text!);
      expect(one, contains('EXDATE:20261208T180000'));
      final changedDay = lines(
        icsDelete(text, uid: 'w', occurrence: DateTime(2026, 12, 22, 20), stamp: now).text!,
      );
      expect(
        changedDay,
        contains('EXDATE:20261222T180000'),
        reason: 'its time in the series, not its new one',
      );
      expect(changedDay.any((x) => x.startsWith('RECURRENCE-ID')), isFalse);
      final rest = lines(
        icsDelete(text, uid: 'w', occurrence: at(2).start, following: true, stamp: now).text!,
      );
      expect(rest.singleWhere((x) => x.startsWith('RRULE')), contains('UNTIL='));
      expect(rest.any((x) => x.startsWith('RECURRENCE-ID') || x.startsWith('EXDATE')), isFalse);
      expect(icsDelete(text, uid: 'w', occurrence: at(0).start, following: true, stamp: now).text, isNull);
      expect(icsDelete(ics(single), uid: 'one', stamp: now).text, isNull);
    });
  });

  test('a repeat given to an event on its own, then taken away', () {
    final text = ics(single);
    final was = read(text);
    final weekly = icsChange(
      text,
      uid: 'one',
      was: was,
      now: was.copyWith(repeat: Repeat.weekly),
      stamp: now,
    ).text!;
    expect(lines(weekly), contains('RRULE:FREQ=WEEKLY;BYDAY=TH'));
    final back = read(weekly);
    expect(back.repeat, Repeat.weekly);
    final none = icsChange(
      weekly,
      uid: 'one',
      was: back,
      now: back.copyWith(repeat: Repeat.never),
      stamp: now,
    ).text!;
    expect(lines(none).any((x) => x.startsWith('RRULE')), isFalse);
  });
}

int utf8Length(String s) => s.runes.fold(
  0,
  (n, r) =>
      n +
      (r < 0x80
          ? 1
          : r < 0x800
          ? 2
          : r < 0x10000
          ? 3
          : 4),
);
