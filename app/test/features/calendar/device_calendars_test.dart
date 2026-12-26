// The device's calendars (internal 1111–1114): the sidebar asks for them once; then each
// account is a section of its calendars and their events show read-only beside the vault's,
// read again when the device says they changed. A made-up device here (EventKit on the phone).
import 'dart:async';

import 'package:flutter/widgets.dart' show Size, Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/calendar/cal_manage.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:note_duo/platform/device_calendars.dart';

import 'support.dart';

DeviceCalendar _cal(String id, String name, String account, {String kind = 'icloud', bool writable = true}) =>
    (
      id: id,
      name: name,
      color: '#FF9500',
      account: account,
      accountId: account.toLowerCase(),
      accountKind: kind,
      writable: writable,
    );

DeviceEvent _time(
  String id,
  String calendar,
  String title,
  DateTime start,
  DateTime end, {
  bool allDay = false,
  String? location,
  String? repeat,
}) => (
  id: id,
  calendar: calendar,
  occurrence: start,
  start: start,
  end: end,
  allDay: allDay,
  title: title,
  location: location,
  notes: null,
  url: null,
  reminder: null,
  repeat: repeat,
  until: null,
  detached: false,
);

/// A device with an iCloud account (Home, Work) and a Google one (Lectures).
final class _Device implements DeviceCalendars {
  _Device(this.status, {this.answer = CalendarAccess.granted});

  CalendarAccess status;
  final CalendarAccess answer;
  int asked = 0, settings = 0;
  final calendarList = [
    _cal('home', 'Home', 'iCloud'),
    _cal('work', 'Work', 'iCloud'),
    _cal('g1', 'Lectures', 'Google', kind: 'caldav'),
  ];
  final times = [
    _time(
      'dentist',
      'home',
      'Recital',
      DateTime(2026, 12, 2, 15),
      DateTime(2026, 12, 2, 16),
      location: 'Mill Street 1',
    ),
    _time('gym', 'work', 'Choir', DateTime(2026, 12, 1, 18), DateTime(2026, 12, 1, 19), repeat: 'weekly'),
    _time('gym', 'work', 'Choir', DateTime(2026, 12, 8, 18), DateTime(2026, 12, 8, 19), repeat: 'weekly'),
    // EventKit ends an all-day event at its last day's last second.
    _time('trip', 'g1', 'Trip', DateTime(2026, 12, 4), DateTime(2026, 12, 6, 23, 59, 59), allDay: true),
    _time('gone', 'deleted-calendar', 'Ghost', DateTime(2026, 12, 2, 9), DateTime(2026, 12, 2, 10)),
  ];
  final _changes = StreamController<void>.broadcast();

  /// What was saved and deleted; [refuse]: the reason the next change isn't taken.
  final saved = <DeviceEventEdit>[];
  final removed = <(String, DateTime, bool)>[];
  String? refuse;

  void changed() => _changes.add(null);

  @override
  bool get available => true;

  @override
  Future<CalendarAccess> access() async => status;

  @override
  Future<CalendarAccess> requestAccess() async {
    asked++;
    if (status == CalendarAccess.notAsked) status = answer;
    return status;
  }

  @override
  Future<void> openSettings() async => settings++;

  @override
  Future<List<DeviceCalendar>> calendars() async =>
      status == CalendarAccess.granted ? calendarList : const [];

  @override
  Future<List<DeviceEvent>> events(DateTime from, DateTime to) async => [
    for (final t in times)
      if (!t.start.isBefore(from) && t.start.isBefore(to)) t,
  ];

  @override
  Stream<void> get changes => _changes.stream;

  /// As EventKit: a time changed alone, or with the ones after it (here only their names).
  @override
  Future<String?> save(DeviceEventEdit e) async {
    if (refuse case final why?) throw DeviceCalendarFailure(why);
    saved.add(e);
    final id = e.id ?? 'new${saved.length}';
    DeviceEvent changed(DeviceEvent t) => (
      id: id,
      calendar: e.calendar,
      occurrence: t.occurrence,
      start: e.start,
      end: e.end,
      allDay: e.allDay,
      title: e.title,
      location: e.location,
      notes: e.notes,
      url: e.url,
      reminder: e.reminder,
      repeat: t.repeat ?? e.repeat,
      until: e.until,
      detached: false,
    );
    if (e.id == null) {
      times.add(changed(_time(id, e.calendar, e.title, e.start, e.end)));
      return id;
    }
    for (final (i, t) in times.indexed.toList()) {
      if (t.id != e.id) continue;
      if (t.occurrence == e.occurrence) {
        times[i] = changed(t);
      } else if (e.following && t.occurrence.isAfter(e.occurrence!)) {
        times[i] = (
          id: t.id,
          calendar: t.calendar,
          occurrence: t.occurrence,
          start: t.start,
          end: t.end,
          allDay: t.allDay,
          title: e.title,
          location: t.location,
          notes: t.notes,
          url: t.url,
          reminder: t.reminder,
          repeat: t.repeat,
          until: t.until,
          detached: false,
        );
      }
    }
    return id;
  }

  @override
  Future<void> remove(String id, DateTime occurrence, {required bool following}) async {
    if (refuse case final why?) throw DeviceCalendarFailure(why);
    removed.add((id, occurrence, following));
    times.removeWhere(
      (t) => t.id == id && (t.occurrence == occurrence || following && t.occurrence.isAfter(occurrence)),
    );
  }
}

Future<void> _calendar(WidgetTester tester, _Device device, {Size size = wide}) =>
    pumpCalendar(tester, size: size, overrides: [deviceCalendarsProvider.overrideWithValue(device)]);

Iterable<String> _titles(WidgetTester tester, DateTime day) =>
    calState(tester).on(day).map((o) => o.event.title);

void main() {
  testWidgets('Show Calendars asks once; then each account is a section, its events beside the vault’s', (
    tester,
  ) async {
    final device = _Device(CalendarAccess.notAsked);
    await _calendar(tester, device);
    expect(_titles(tester, DateTime(2026, 12, 2)), isNot(contains('Recital')));
    await sideTo(tester, key('device-calendars-ask'));
    await press(tester, inSide(key('device-calendars-ask')));
    expect(device.asked, 1);
    expect(key('device-calendars-ask'), findsNothing);

    for (final k in ['side-account-icloud', 'side-account-google']) {
      await sideTo(tester, key(k));
      expect(inSide(key(k)), findsOneWidget, reason: k);
    }
    await sideTo(tester, key('calendar-device:g1'));
    expect(inSide(find.text('Lectures')), findsOneWidget);

    final state = calState(tester);
    expect(state.calendarOf('device:home').readOnly, isFalse, reason: 'its account lets it change');
    expect(state.accountOf('device:work'), 'iCloud');
    expect(_titles(tester, DateTime(2026, 12, 2)), contains('Recital'));
    expect(
      _titles(tester, DateTime(2026, 12, 2)),
      isNot(contains('Ghost')),
      reason: 'no calendar of its own',
    );
    for (final day in [1, 8]) {
      expect(_titles(tester, DateTime(2026, 12, day)), contains('Choir'), reason: 'each time of a series');
    }
    for (final day in [4, 5, 6]) {
      expect(_titles(tester, DateTime(2026, 12, day)), contains('Trip'), reason: '$day');
    }
    expect(_titles(tester, DateTime(2026, 12, 7)), isNot(contains('Trip')), reason: 'ends on the 6th');

    state.toggleCalendar('device:home');
    await settle(tester);
    expect(_titles(tester, DateTime(2026, 12, 2)), isNot(contains('Recital')), reason: 'hidden');
  });

  testWidgets('a no: the section says where access is given back, Open Settings goes there', (tester) async {
    final device = _Device(CalendarAccess.notAsked, answer: CalendarAccess.denied);
    await _calendar(tester, device);
    await sideTo(tester, key('device-calendars-ask'));
    await press(tester, inSide(key('device-calendars-ask')));
    await sideTo(tester, key('device-calendars-settings'));
    await press(tester, inSide(key('device-calendars-settings')));
    expect((device.asked, device.settings), (1, 1));
    expect(find.textContaining('can’t read this device’s calendars'), findsOneWidget);
    expect(calState(tester).accounts, isEmpty);
  });

  testWidgets(
    "already allowed: read at once, again when the device says they changed; a device event's details",
    (tester) async {
      final device = _Device(CalendarAccess.granted);
      await _calendar(tester, device, size: phone);
      expect(key('device-calendars-ask'), findsNothing);
      expect(_titles(tester, DateTime(2026, 12, 2)), contains('Recital'));

      device.times.add(_time('new', 'home', 'Haircut', DateTime(2026, 12, 3, 11), DateTime(2026, 12, 3, 12)));
      device.changed();
      await tester.pump(const Duration(milliseconds: 400));
      await settle(tester);
      expect(_titles(tester, DateTime(2026, 12, 3)), contains('Haircut'));

      await tap(tester, inPage(key('event-Recital')).first);
      expect(key('event-detail'), findsOneWidget);
      expect(find.text('iCloud · Home'), findsOneWidget);
      expect(find.text('Mill Street 1'), findsOneWidget);
      for (final k in ['detail-edit', 'detail-delete']) {
        expect(key(k), findsOneWidget, reason: k);
      }
      expect(key('detail-note'), findsNothing, reason: 'no note of its own');
      expect(key('detail-device'), findsNothing, reason: 'its calendar can be changed');
    },
  );

  testWidgets('a device event edited: saved on the device, its time alone; the change shown', (tester) async {
    final device = _Device(CalendarAccess.granted);
    await _calendar(tester, device, size: phone);
    await tap(tester, inPage(key('event-Recital')).first);
    await tap(tester, key('detail-edit'));
    expect(key('picker-Repeat'), findsOneWidget, reason: 'it doesn’t repeat yet');
    await type(tester, 'event-title', 'School recital');
    await tap(tester, key('event-save'));
    final e = device.saved.single;
    expect(
      (e.id, e.calendar, e.occurrence, e.following),
      ('dentist', 'home', DateTime(2026, 12, 2, 15), false),
    );
    expect(
      (e.title, e.location, e.changeReminder, e.repeat),
      ('School recital', 'Mill Street 1', false, null),
    );
    expect(_titles(tester, DateTime(2026, 12, 2)), contains('School recital'));
    expect(_titles(tester, DateTime(2026, 12, 2)), isNot(contains('Recital')));
  });

  testWidgets('a repeating device event: Save and Delete ask for this time only or the future ones', (
    tester,
  ) async {
    final device = _Device(CalendarAccess.granted);
    await _calendar(tester, device, size: phone);
    await tap(tester, inPage(key('event-Choir')).first);
    expect(find.text('Every week on Tuesday'), findsOneWidget);
    await tap(tester, key('detail-edit'));
    expect(key('picker-Repeat'), findsNothing, reason: 'the Calendar app changes a series');
    await type(tester, 'event-title', 'Spin class');
    await tap(tester, key('event-save'));
    expect(key('save-menu'), findsOneWidget);
    await press(tester, key('save-following'));
    final e = device.saved.single;
    expect((e.id, e.occurrence, e.following), ('gym', DateTime(2026, 12, 1, 18), true));
    for (final day in [1, 8]) {
      expect(_titles(tester, DateTime(2026, 12, day)), contains('Spin class'), reason: '$day');
    }

    await tap(tester, inPage(key('event-Spin class')).first);
    await tap(tester, key('detail-delete'));
    expect(key('delete-menu'), findsOneWidget);
    await press(tester, key('delete-one'));
    expect(device.removed.single, ('gym', DateTime(2026, 12, 1, 18), false));
    expect(_titles(tester, DateTime(2026, 12, 1)), isNot(contains('Spin class')));
    expect(_titles(tester, DateTime(2026, 12, 8)), contains('Spin class'), reason: 'the next one stays');
  });

  testWidgets("a new event: the editor offers the device's calendars named with their account", (
    tester,
  ) async {
    final device = _Device(CalendarAccess.granted);
    device.calendarList.add(_cal('bd', 'Birthdays', 'Other', kind: 'birthdays', writable: false));
    await _calendar(tester, device, size: phone);
    await press(tester, key('add'));
    await press(tester, key('new-event'));
    await type(tester, 'event-title', 'Seminar');
    await tap(tester, key('picker-Calendar'));
    expect(find.text('Lectures · Google'), findsOneWidget);
    expect(key('pick-device:bd'), findsNothing, reason: 'its account doesn’t let it change');
    await press(tester, key('pick-device:g1'));
    await tap(tester, key('event-save'));
    final e = device.saved.single;
    expect((e.id, e.calendar, e.title, e.allDay), (null, 'g1', 'Seminar', false));
    expect(_titles(tester, today), contains('Seminar'));
  });

  testWidgets("a change the device doesn't take: its reason in a toast, the event as it was", (tester) async {
    final device = _Device(CalendarAccess.granted)..refuse = 'The calendar is read-only now.';
    await _calendar(tester, device, size: phone);
    await tap(tester, inPage(key('event-Recital')).first);
    await tap(tester, key('detail-edit'));
    await type(tester, 'event-title', 'Moved');
    await tap(tester, key('event-save'));
    expect(find.text('The calendar is read-only now.'), findsOneWidget);
    expect(_titles(tester, DateTime(2026, 12, 2)), contains('Recital'));
    expect(_titles(tester, DateTime(2026, 12, 2)), isNot(contains('Moved')));
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets("a calendar its account doesn't let change: no Edit or Delete, it says why", (tester) async {
    final device = _Device(CalendarAccess.granted);
    device.calendarList[2] = _cal('g1', 'Lectures', 'Google', kind: 'caldav', writable: false);
    await _calendar(tester, device, size: phone);
    expect(calState(tester).calendarOf('device:g1').readOnly, isTrue);
    expect(calState(tester).calendarOf('device:home').readOnly, isFalse);
    await tap(tester, inPage(key('event-Trip')).first);
    expect(key('detail-device'), findsOneWidget);
    for (final k in ['detail-edit', 'detail-delete', 'detail-note']) {
      expect(key(k), findsNothing, reason: k);
    }
  });

  testWidgets("its words and button start where the other sections' hints do (internal 1166)", (
    tester,
  ) async {
    await _calendar(tester, _Device(CalendarAccess.notAsked));
    await sideTo(tester, key('device-calendars-ask'));
    final words = find.descendant(of: key('device-calendars-text'), matching: find.byType(Text));
    final none = find.text('No subscriptions', skipOffstage: false);
    expect(tester.getRect(words).left, tester.getRect(none).left);
    expect(tester.getRect(key('device-calendars-ask')).left, tester.getRect(none).left);
  });

  testWidgets('a system without device calendars: no section for them', (tester) async {
    await pumpCalendar(tester, size: wide);
    expect(key('side-device'), findsNothing);
    expect(calState(tester).accounts, isEmpty);
  });

  test("the channel's calendars and times; one that isn't one is left out", () {
    expect(
      EventKitCalendars.calendarOf({
        'id': 'A1',
        'name': 'Home',
        'color': '#34C759',
        'account': 'iCloud',
        'accountId': 'S1',
        'accountKind': 'icloud',
        'writable': true,
      }),
      (
        id: 'A1',
        name: 'Home',
        color: '#34C759',
        account: 'iCloud',
        accountId: 'S1',
        accountKind: 'icloud',
        writable: true,
      ),
    );
    expect(EventKitCalendars.calendarOf({'name': 'No id'}), isNull);
    final start = DateTime(2026, 12, 1, 9), end = DateTime(2026, 12, 1, 10);
    final t = EventKitCalendars.eventOf({
      'id': 'E1',
      'calendar': 'A1',
      'occurrence': start.millisecondsSinceEpoch,
      'start': start.millisecondsSinceEpoch,
      'end': end.millisecondsSinceEpoch,
      'title': 'Standup',
      'notes': '',
      'repeat': 'weekly',
      'reminder': 15,
    })!;
    expect(
      (t.start, t.end, t.title, t.notes, t.repeat, t.reminder, t.allDay),
      (start, end, 'Standup', null, 'weekly', 15, false),
    );
    expect(EventKitCalendars.eventOf({'id': 'E2', 'calendar': 'A1', 'start': 'soon'}), isNull);
  });

  test('a time as an event: its own id, all-day ends on its last day, untitled named', () {
    final e = deviceEventOf(_time('E', 'A', ' ', DateTime(2026, 12, 1, 9), DateTime(2026, 12, 1, 10)));
    expect(e.id, 'device:E@${DateTime(2026, 12, 1, 9).millisecondsSinceEpoch}');
    expect((e.calendar, e.title, e.repeats), ('device:A', 'Untitled', false), reason: 'each time alone');
    for (final (end, last) in [
      (DateTime(2026, 12, 1, 23, 59, 59), DateTime(2026, 12, 1)),
      (DateTime(2026, 12, 2), DateTime(2026, 12, 1)),
      (DateTime(2026, 12, 3), DateTime(2026, 12, 2)),
    ]) {
      final a = deviceEventOf(_time('A', 'A', 'Off', DateTime(2026, 12, 1), end, allDay: true));
      expect((a.start, a.end, a.allDay), (DateTime(2026, 12, 1), last, true), reason: '$end');
    }
  });

  test('accounts in the order the device lists them, their calendars by name', () {
    final groups = deviceAccounts([
      _cal('w', 'work', 'iCloud'),
      _cal('g', 'Lectures', 'Google'),
      _cal('h', 'Home', 'iCloud'),
      _cal('x', 'Other one', ''),
    ]);
    expect(
      [for (final g in groups) '${g.name}: ${g.calendars.map((c) => c.name).join(', ')}'],
      ['iCloud: Home, work', 'Google: Lectures', 'Other: Other one'],
    );
  });
}
