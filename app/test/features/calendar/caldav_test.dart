// CalDAV accounts (internal 1127–1132): added in the sidebar (signed in and their calendars
// found before they are kept, on this device), each a section of its calendars whose events
// show beside the vault's; changes written back to the server line by line, guarded by ETags.
// The server is a made-up one in memory (`MemoryCalDav`); its events are made up here.
import 'dart:convert';

import 'package:caldav/caldav.dart';
import 'package:caldav/testing.dart';
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/calendar/cal_state.dart';
import 'package:note_duo/features/calendar/device_writes.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:note_duo/platform/device_zone.dart';
import 'package:planner/planner.dart';

import 'support.dart';

String _ics(List<String> body) =>
    '${['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Other//EN', ...body, 'END:VCALENDAR'].join('\r\n')}\r\n';

final _dentist = _ics([
  'BEGIN:VEVENT',
  'UID:dentist',
  'SUMMARY:Optician',
  'DTSTART:20261202T150000',
  'DTEND:20261202T160000',
  'LOCATION:Mill Street 1',
  'ATTENDEE;CN=Bo:mailto:bo@example.com',
  'END:VEVENT',
]);

final _yoga = _ics([
  'BEGIN:VEVENT',
  'UID:yoga',
  'SUMMARY:Yoga',
  'DTSTART:20261201T180000',
  'DTEND:20261201T190000',
  'RRULE:FREQ=WEEKLY;COUNT=6',
  'END:VEVENT',
]);

final _standup = _ics([
  'BEGIN:VEVENT',
  'UID:standup',
  'SUMMARY:Standup',
  'DTSTART:20261202T090000',
  'DTEND:20261202T091500',
  'END:VEVENT',
]);

/// An account with Home (Optician, Yoga) and a shared, read-only Team (Standup).
MemoryCalDav _server() {
  final server = MemoryCalDav();
  server.bySlug['home'] = FakeCalendar('Home', color: '#FF2968FF')
    ..put('dentist.ics', _dentist)
    ..put('yoga.ics', _yoga);
  server.bySlug['team'] = FakeCalendar('Team', writable: false)..put('standup.ics', _standup);
  return server;
}

const _id = 'acc1';
final _home = 'caldav:$_id:/calendars/ana/home/', _team = 'caldav:$_id:/calendars/ana/team/';

/// The account as kept on this device, its password in the keychain.
(MemoryCalDavStore, MemoryCalDavPasswords) _added() {
  final store = MemoryCalDavStore()
    ..files['caldav-accounts.json'] = jsonEncode([
      {
        'id': _id,
        'name': 'iCloud',
        'kind': 'icloud',
        'server': 'https://dav.example.com/',
        'user': 'ana',
        'home': 'https://dav.example.com/calendars/ana/',
      },
    ]);
  return (store, MemoryCalDavPasswords()..passwords[_id] = 'secret');
}

Future<void> _calendar(
  WidgetTester tester,
  MemoryCalDav server,
  MemoryCalDavStore store,
  MemoryCalDavPasswords passwords, {
  Size size = phone,
}) => pumpCalendar(
  tester,
  size: size,
  overrides: [
    calDavConnectProvider.overrideWithValue(server.signIn),
    calDavPasswordsProvider.overrideWithValue(passwords),
    calDavStoreProvider.overrideWith((ref) async => store),
    calDavReadProvider.overrideWithValue((items) async => readCalDavObjects(items)),
    deviceZoneProvider.overrideWithValue(const FixedZone(null)),
  ],
);

Iterable<String> _titles(WidgetTester tester, DateTime day) =>
    calState(tester).on(day).map((o) => o.event.title);

String _object(MemoryCalDav server, String calendar, String file) =>
    server.bySlug[calendar]!.objects[file]!.text.replaceAll('\r\n ', '');

void main() {
  testWidgets('Add Account signs in first: a wrong password says so; then its calendars and events show', (
    tester,
  ) async {
    final server = _server(), store = MemoryCalDavStore(), passwords = MemoryCalDavPasswords();
    await _calendar(tester, server, store, passwords, size: wide);
    await sideTo(tester, key('side-caldav-action'));
    await press(tester, inSide(key('side-caldav-action')));
    expect(find.textContaining('App-Specific Passwords'), findsOneWidget, reason: 'iCloud’s words first');
    await tester.enterText(field('caldav-user'), 'ana');
    await tester.enterText(field('caldav-password'), 'nope');
    await press(tester, key('caldav-add'));
    expect(find.text('The user name or the app password is wrong.'), findsOneWidget);
    expect(store.files, isEmpty);

    await tester.enterText(field('caldav-password'), 'secret');
    await press(tester, key('caldav-add'));
    await settle(tester);
    expect(key('caldav-add'), findsNothing, reason: 'the dialog closed');
    final [account as Map] = jsonDecode(store.files['caldav-accounts.json']!) as List;
    expect((account['kind'], account['name'], account['user']), ('icloud', 'iCloud', 'ana'));
    expect(account.containsKey('password'), isFalse, reason: 'never in the file');
    final id = account['id'] as String;
    expect(passwords.passwords[id], 'secret');

    await sideTo(tester, key('side-caldav-$id'));
    final state = calState(tester);
    final home = 'caldav:$id:/calendars/ana/home/';
    expect(inSide(find.descendant(of: key('calendar-$home'), matching: find.text('Home'))), findsOneWidget);
    expect(state.calendarOf(home).readOnly, isFalse);
    expect(state.calendarOf('caldav:$id:/calendars/ana/team/').readOnly, isTrue);
    expect(_titles(tester, DateTime(2026, 12, 2)), containsAll(['Optician', 'Standup']));
    for (final day in [1, 8, 15]) {
      expect(_titles(tester, DateTime(2026, 12, day)), contains('Yoga'), reason: '$day');
    }
    expect(store.files['caldav/$id.json'], contains('Optician'), reason: 'its copy kept for next time');
  });

  testWidgets('an event edited: only its changed lines go to the server, over its ETag', (tester) async {
    final server = _server();
    final (store, passwords) = _added();
    await _calendar(tester, server, store, passwords);
    await tap(tester, inPage(key('event-Optician')).first);
    expect(find.text('iCloud · Home'), findsOneWidget);
    expect(key('detail-note'), findsNothing, reason: 'no note of its own');
    await tap(tester, key('detail-edit'));
    await type(tester, 'event-title', 'Optician (check-up)');
    await tap(tester, key('event-save'));
    await settle(tester);

    final text = _object(server, 'home', 'dentist.ics');
    expect(text, contains('SUMMARY:Optician (check-up)'));
    expect(text, contains('ATTENDEE;CN=Bo:mailto:bo@example.com'), reason: 'a guest kept');
    expect(text, contains('DTSTART:20261202T150000'), reason: 'its time untouched');
    expect(server.calls.where((c) => c.startsWith('PUT')), hasLength(1));
    expect(_titles(tester, DateTime(2026, 12, 2)), contains('Optician (check-up)'));
  });

  testWidgets('a series: one time changed is a changed day; one time deleted is left out', (tester) async {
    final server = _server();
    final (store, passwords) = _added();
    await _calendar(tester, server, store, passwords);
    final state = calState(tester);
    final yoga = state.byId['$_home/yoga']!;
    final second = yoga.on(DateTime(2026, 12, 8))!;
    state.saveEvent(second.alone.copyWith(title: 'Yoga outside'), only: DateTime(2026, 12, 8));
    await settle(tester);
    expect(_object(server, 'home', 'yoga.ics'), contains('RECURRENCE-ID:20261208T180000'));
    expect(_titles(tester, DateTime(2026, 12, 8)), contains('Yoga outside'));
    expect(_titles(tester, DateTime(2026, 12, 15)), contains('Yoga'));

    await tap(tester, inPage(key('event-Yoga')).first);
    await tap(tester, key('detail-delete'));
    expect(key('delete-menu'), findsOneWidget);
    await press(tester, key('delete-one'));
    await settle(tester);
    expect(_object(server, 'home', 'yoga.ics'), contains('EXDATE:20261201T180000'));
    expect(_titles(tester, DateTime(2026, 12, 1)), isNot(contains('Yoga')));
    expect(_titles(tester, DateTime(2026, 12, 15)), contains('Yoga'), reason: 'the others stay');
  });

  testWidgets('a new event in a CalDAV calendar: a new object; an event deleted: its object gone', (
    tester,
  ) async {
    final server = _server();
    final (store, passwords) = _added();
    await _calendar(tester, server, store, passwords);
    final state = calState(tester);
    expect([for (final c in state.calendarsFor(null)) c.name], contains('Home · iCloud'));
    expect(state.calendarsFor(null).map((c) => c.id), isNot(contains(_team)), reason: 'read-only');
    state.saveEvent(
      CalEvent(
        id: '',
        calendar: _home,
        title: 'Haircut',
        start: DateTime(2026, 12, 3, 11),
        end: DateTime(2026, 12, 3, 12),
      ),
    );
    await settle(tester);
    final made = server.bySlug['home']!.objects.entries.where((o) => o.value.text.contains('Haircut'));
    expect(made, hasLength(1));
    expect(made.single.value.text, matches(RegExp(r'DTSTART:20261203T\d{6}Z')), reason: 'no zone: UTC');
    expect(_titles(tester, DateTime(2026, 12, 3)), contains('Haircut'));

    state.deleteEvent(state.byId['$_home/dentist']!);
    await settle(tester);
    expect(server.bySlug['home']!.objects.containsKey('dentist.ics'), isFalse);
    expect(_titles(tester, DateTime(2026, 12, 2)), isNot(contains('Optician')));
  });

  testWidgets('changed on the server meanwhile: not overwritten, a toast, the server’s version shown', (
    tester,
  ) async {
    final server = _server();
    final (store, passwords) = _added();
    await _calendar(tester, server, store, passwords);
    server.bySlug['home']!.put(
      'dentist.ics',
      _dentist.replaceAll('SUMMARY:Optician', 'SUMMARY:Optician (moved)'),
    );
    final state = calState(tester);
    final was = state.byId['$_home/dentist']!;
    state.saveEvent(was.copyWith(title: 'Mine'));
    await settle(tester);
    expect(_object(server, 'home', 'dentist.ics'), contains('Optician (moved)'));
    expect(key('device-problem'), findsOneWidget);
    expect(find.textContaining('changed on the server'), findsOneWidget);
    expect(_titles(tester, DateTime(2026, 12, 2)), contains('Optician (moved)'));
  });

  testWidgets('a read-only calendar’s event says so; the account removed from its section’s menu', (
    tester,
  ) async {
    final server = _server();
    final (store, passwords) = _added();
    await _calendar(tester, server, store, passwords, size: wide);
    final state = calState(tester);
    expect(state.canChange(state.byId['$_team/standup']!), isFalse);
    expect(state.canChange(state.byId['$_home/dentist']!), isTrue);

    await sideTo(tester, key('side-caldav-$_id'));
    await tester.longPress(inSide(find.text('iCloud')));
    await settle(tester);
    expect(find.textContaining('Synced'), findsOneWidget);
    await press(tester, key('caldav-remove'));
    await press(tester, key('caldav-remove-confirm'));
    await settle(tester);
    expect(key('side-caldav-$_id'), findsNothing);
    expect(passwords.passwords, isEmpty);
    expect(store.files.containsKey('caldav/$_id.json'), isFalse);
    expect(_titles(tester, DateTime(2026, 12, 2)), isNot(contains('Optician')));
  });

  testWidgets('no connection: its copy shows, the reason under its calendars', (tester) async {
    final server = _server();
    final (store, passwords) = _added();
    await _calendar(tester, server, store, passwords, size: wide);
    server.failure = const DavFailure('No connection to the server.');
    await calState(tester).calDavSync!.sync(_id);
    await settle(tester);
    await sideTo(tester, key('caldav-problem-$_id'));
    expect(inSide(find.text('No connection to the server.')), findsOneWidget);
    expect(_titles(tester, DateTime(2026, 12, 2)), contains('Optician'), reason: 'as last synced');
  });
}
