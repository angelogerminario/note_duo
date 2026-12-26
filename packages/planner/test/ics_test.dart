// An iCalendar feed read as a subscribed calendar's events (FILE_FORMATS.md "Subscriptions"):
// times in a zone, in UTC and floating, all-day ends, durations, series with their skipped and
// changed days, text escapes and folded lines. Instants are checked in UTC, days through the
// device's clock, so the tests hold in any zone.
import 'package:planner/planner.dart';
import 'package:test/test.dart';

String _feed(String events, {String head = ''}) =>
    'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Test//EN\r\n$head${events.trim().replaceAll('\n', '\r\n')}\r\nEND:VCALENDAR\r\n';

List<CalEvent> _events(String events, {String head = ''}) =>
    readIcs(_feed(events, head: head), calendar: 'feed:t').events;

/// The device's day of the UTC instant given.
DateTime _dayOf(int y, int m, int d, int h) => dayOnly(DateTime.utc(y, m, d, h).toLocal());

void main() {
  test('the name, a timed event in a zone, in UTC, floating', () {
    final feed = readIcs(
      _feed('''
BEGIN:VEVENT
UID:a
SUMMARY:Algebra
DTSTART;TZID=Europe/Rome:20261201T090000
DTEND;TZID=Europe/Rome:20261201T110000
LOCATION:Room 3
END:VEVENT
BEGIN:VEVENT
UID:b
SUMMARY:Call
DTSTART:20261202T150000Z
DTEND:20261202T153000Z
END:VEVENT
BEGIN:VEVENT
UID:c
SUMMARY:Floating
DTSTART:20261203T080000
DTEND:20261203T090000
END:VEVENT
''', head: 'X-WR-CALNAME:Uni\r\n'),
      calendar: 'feed:t',
    );
    expect(feed.name, 'Uni');
    final [a, b, c] = feed.events;
    expect(a.id, 'feed:t/a');
    expect(a.calendar, 'feed:t');
    expect(a.title, 'Algebra');
    expect(a.location, 'Room 3');
    expect(a.start.toUtc(), DateTime.utc(2026, 12, 1, 8), reason: 'Rome is an hour ahead in winter');
    expect(a.end.toUtc(), DateTime.utc(2026, 12, 1, 10));
    expect(b.start.toUtc(), DateTime.utc(2026, 12, 2, 15));
    expect(c.start, DateTime(2026, 12, 3, 8), reason: 'floating: as written');
    expect(a.allDay, isFalse);
  });

  test("all day: DTEND the day after its last; one day without DTEND; a DURATION's end", () {
    final [trip, day, talk] = _events('''
BEGIN:VEVENT
UID:trip
SUMMARY:Trip
DTSTART;VALUE=DATE:20261210
DTEND;VALUE=DATE:20261213
END:VEVENT
BEGIN:VEVENT
UID:day
SUMMARY:Exam day
DTSTART;VALUE=DATE:20261215
END:VEVENT
BEGIN:VEVENT
UID:talk
SUMMARY:Talk
DTSTART:20261216T100000Z
DURATION:PT1H30M
END:VEVENT
''');
    expect(trip.allDay, isTrue);
    expect((trip.start, trip.end), (DateTime(2026, 12, 10), DateTime(2026, 12, 12)));
    expect((day.start, day.end), (DateTime(2026, 12, 15), DateTime(2026, 12, 15)));
    expect(talk.end.difference(talk.start), const Duration(minutes: 90));
  });

  test('a series: its UTC UNTIL keeps its last time; EXDATE and a changed day skip theirs', () {
    final events = _events('''
BEGIN:VEVENT
UID:lab
SUMMARY:Lab
DTSTART;TZID=Europe/Rome:20261201T090000
DTEND;TZID=Europe/Rome:20261201T100000
RRULE:FREQ=WEEKLY;UNTIL=20261222T080000Z
EXDATE;TZID=Europe/Rome:20261208T090000
END:VEVENT
BEGIN:VEVENT
UID:lab
SUMMARY:Lab (room 2)
RECURRENCE-ID;TZID=Europe/Rome:20261215T090000
DTSTART;TZID=Europe/Rome:20261215T140000
DTEND;TZID=Europe/Rome:20261215T150000
END:VEVENT
''');
    final lab = events.firstWhere((e) => e.id == 'feed:t/lab');
    final moved = events.firstWhere((e) => e.series != null);
    expect(lab.repeats, isTrue);
    expect(lab.on(_dayOf(2026, 12, 1, 8)), isNotNull);
    expect(lab.on(_dayOf(2026, 12, 8, 8)), isNull, reason: 'EXDATE');
    expect(lab.on(_dayOf(2026, 12, 15, 8)), isNull, reason: 'changed on its own');
    expect(lab.on(_dayOf(2026, 12, 22, 8)), isNotNull, reason: 'UNTIL is its last time');
    expect(lab.on(_dayOf(2026, 12, 29, 8)), isNull);
    expect(moved.series, lab.id);
    expect(moved.title, 'Lab (room 2)');
    expect(moved.repeats, isFalse);
    expect(moved.start.toUtc(), DateTime.utc(2026, 12, 15, 13));
  });

  test('a COUNT, a monthly rule of its own; a cancelled event and a cancelled day left out', () {
    final events = _events('''
BEGIN:VEVENT
UID:m
SUMMARY:Meeting
DTSTART:20261208T100000
RRULE:FREQ=MONTHLY;BYDAY=2TU;COUNT=3
END:VEVENT
BEGIN:VEVENT
UID:gone
SUMMARY:Gone
STATUS:CANCELLED
DTSTART:20261209T100000
END:VEVENT
BEGIN:VEVENT
UID:m
RECURRENCE-ID:20270112T100000
STATUS:CANCELLED
DTSTART:20270112T100000
END:VEVENT
''');
    expect(events.map((e) => e.title), ['Meeting']);
    final m = events.single;
    expect(m.on(DateTime(2026, 12, 8)), isNotNull);
    expect(m.on(DateTime(2027, 1, 12)), isNull, reason: 'that day cancelled');
    expect(m.on(DateTime(2027, 2, 9)), isNotNull);
    expect(m.on(DateTime(2027, 3, 9)), isNull, reason: 'COUNT=3');
  });

  test('folded lines, escaped text, quoted parameters, a group prefix, LF only', () {
    final feed = readIcs(
      'BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:x\nSUMMARY:Review\\, part 1\\; then\n  lunch\n'
      'DESCRIPTION:Line one\\nLine two\\\\\nLOCATION;ALTREP="http://a.b/c:d":Room\nitem1.URL:https://meet.example/abc\n'
      'DTSTART:20261201T100000\nEND:VEVENT\nEND:VCALENDAR\n',
      calendar: 'feed:t',
    );
    final e = feed.events.single;
    expect(e.title, 'Review, part 1; then lunch');
    expect(e.notes, 'Line one\nLine two\\');
    expect(e.location, 'Room');
    expect(e.link, 'https://meet.example/abc');
    expect(feed.name, isNull);
  });

  test("Windows' and Mozilla's zone names; an unknown zone takes the feed's, else floats", () {
    final events = _events('''
BEGIN:VEVENT
UID:w
DTSTART;TZID=W. Europe Standard Time:20260701T090000
END:VEVENT
BEGIN:VEVENT
UID:z
DTSTART;TZID=/mozilla.org/20050126_1/Europe/Rome:20260701T090000
END:VEVENT
BEGIN:VEVENT
UID:u
DTSTART;TZID=Somewhere Else:20260701T090000
END:VEVENT
''', head: 'X-WR-TIMEZONE:America/New_York\r\n');
    final [w, z, u] = events;
    expect(w.start.toUtc(), DateTime.utc(2026, 7, 1, 7), reason: 'Berlin in summer');
    expect(z.start.toUtc(), DateTime.utc(2026, 7, 1, 7));
    expect(u.start.toUtc(), DateTime.utc(2026, 7, 1, 13), reason: "the feed's zone");
    expect(
      readIcs(
        _feed('BEGIN:VEVENT\nUID:f\nDTSTART;TZID=Nowhere:20260701T090000\nEND:VEVENT'),
        calendar: 'c',
      ).events.single.start,
      DateTime(2026, 7, 1, 9),
    );
  });

  test('same UIDs twice get ids of their own; events without UID or DTSTART', () {
    final events = _events('''
BEGIN:VEVENT
UID:same
DTSTART:20261201T100000
END:VEVENT
BEGIN:VEVENT
UID:same
DTSTART:20261202T100000
END:VEVENT
BEGIN:VEVENT
SUMMARY:No uid
DTSTART:20261203T100000
END:VEVENT
BEGIN:VEVENT
UID:nostart
SUMMARY:Broken
END:VEVENT
''');
    expect(events.map((e) => e.id), ['feed:t/same', 'feed:t/same#2', 'feed:t/event-2']);
    expect(events.last.title, 'No uid');
  });

  test('feedUri: webcal over https, no scheme as https, others refused', () {
    expect(feedUri(' webcal://example.com/a.ics ').toString(), 'https://example.com/a.ics');
    expect(feedUri('webcals://example.com/a.ics').toString(), 'https://example.com/a.ics');
    expect(feedUri('example.com/a.ics').toString(), 'https://example.com/a.ics');
    expect(feedUri('http://example.com/a.ics').toString(), 'http://example.com/a.ics');
    expect(feedUri('ftp://example.com/a.ics'), isNull);
    expect(feedUri(''), isNull);
  });
}
