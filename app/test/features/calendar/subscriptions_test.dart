// Calendars subscribed to by link (internal 1104–1107): + in the sidebar's Subscriptions
// fetches the link before keeping it in the vault's `.noteduo/subscriptions.json`; its events
// show read-only; each device keeps the feed's copy and fetches it again when it is an hour old;
// a hold on its row refreshes, renames, recolours and unsubscribes. Feeds are made up here.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/calendar/cal_manage.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:planner/mock_planner.dart';
import 'package:planner/planner.dart';

import 'support.dart';

/// A made-up university's timetable: Algebra on Tuesdays at 9 from 1 December, four times.
const _timetable = '''
BEGIN:VCALENDAR
VERSION:2.0
X-WR-CALNAME:Uni
BEGIN:VEVENT
UID:alg
SUMMARY:Algebra
DTSTART:20261201T090000
DTEND:20261201T110000
LOCATION:Room 3
RRULE:FREQ=WEEKLY;COUNT=4
END:VEVENT
END:VCALENDAR
''';

String _one(String title) =>
    'BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:x\nSUMMARY:$title\nDTSTART:20261201T140000\nEND:VEVENT\nEND:VCALENDAR\n';

final class _Store implements FeedStore {
  final kept = <String, ({String text, DateTime fetched})>{};

  @override
  Future<({String text, DateTime fetched})?> read(String id) async => kept[id];

  @override
  Future<void> write(String id, String text, DateTime fetched) async =>
      kept[id] = (text: text, fetched: fetched);

  @override
  Future<void> delete(String id) async => kept.remove(id);
}

/// The feeds on the made-up web: a link's text, a 404 elsewhere.
final class _Web {
  final pages = <String, String>{'https://uni.example/timetable.ics': _timetable};
  final asked = <Uri>[];

  Future<String> fetch(Uri uri) async {
    asked.add(uri);
    return pages[uri.toString()] ?? (throw const FeedFailure('The link wasn’t found (404).'));
  }
}

const _file = '.noteduo/subscriptions.json';

Future<Map<String, Object?>?> _subscriptions(WidgetTester tester) async {
  final text = await noteText(tester, _file);
  return text == null ? null : json.decode(text) as Map<String, Object?>;
}

Future<void> _calendar(
  WidgetTester tester,
  _Web web,
  _Store store, {
  Map<String, String> files = const {},
  Size size = wide,
}) => pumpCalendar(
  tester,
  size: size,
  files: {...mockPlannerFiles(today), ...files},
  overrides: [
    feedFetchProvider.overrideWithValue(web.fetch),
    feedReadProvider.overrideWithValue((text, calendar) async => readIcs(text, calendar: calendar)),
    feedStoreProvider.overrideWith((ref) async => store),
  ],
);

/// A hold on [row] in the sidebar, then [item] of its menu.
Future<void> _hold(WidgetTester tester, String row, String item) async {
  await sideTo(tester, key(row));
  await tester.longPress(inSide(key(row)));
  await settle(tester);
  await press(tester, key(item));
}

Future<void> _subscribe(WidgetTester tester, String link) async {
  await tester.enterText(field('subscribe-link'), link);
  await press(tester, key('subscribe-done'));
  await settle(tester);
}

void main() {
  testWidgets(
    '+ subscribes to a link: kept in the vault, named by the feed, its events read-only on their days',
    (tester) async {
      final web = _Web(), store = _Store();
      await _calendar(tester, web, store);
      await sideTo(tester, key('side-subscriptions-action'));
      await press(tester, inSide(key('side-subscriptions-action')));
      await _subscribe(tester, 'webcal://uni.example/timetable.ics');

      expect(web.asked.map((u) => '$u'), [
        'https://uni.example/timetable.ics',
      ], reason: 'once: its copy is kept');
      final [entry as Map] = (await _subscriptions(tester))!['calendars']! as List;
      expect(entry['url'], 'webcal://uni.example/timetable.ics', reason: 'as it was pasted');
      expect(entry['name'], 'Uni', reason: "the feed's X-WR-CALNAME");
      final id = entry['id'] as String, calendar = 'feed:$id';
      expect(store.kept[id]?.text, _timetable);

      final state = calState(tester);
      expect(inSide(key('calendar-$calendar')), findsOneWidget);
      expect(state.calendarOf(calendar).readOnly, isTrue);
      expect(state.on(DateTime(2026, 12, 8)).map((o) => o.event.title), contains('Algebra'));
      expect(
        state.on(DateTime(2026, 12, 29)).map((o) => o.event.title),
        isNot(contains('Algebra')),
        reason: 'COUNT=4',
      );

      state.toggleCalendar(calendar);
      await settle(tester);
      expect(
        state.on(DateTime(2026, 12, 8)).map((o) => o.event.title),
        isNot(contains('Algebra')),
        reason: 'hidden',
      );
    },
  );

  testWidgets("a link that can't be read: the dialog says why and nothing is kept", (tester) async {
    final web = _Web(), store = _Store();
    await _calendar(tester, web, store);
    await sideTo(tester, key('side-subscriptions-action'));
    await press(tester, inSide(key('side-subscriptions-action')));
    await _subscribe(tester, 'https://uni.example/gone.ics');
    expect(find.text('The link wasn’t found (404).'), findsOneWidget);
    await _subscribe(tester, 'ftp://uni.example/a.ics');
    expect(find.textContaining('That isn’t a web address'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await settle(tester);
    expect(await _subscriptions(tester), isNull);
    expect(store.kept, isEmpty);
  });

  testWidgets("another device's subscription: its copy shown, fetched again only when an hour old", (
    tester,
  ) async {
    final web = _Web(), store = _Store();
    web.pages['https://a.example/new.ics'] = _one('Fresh');
    store.kept
      ..['young'] = (text: _one('Kept'), fetched: now.subtract(const Duration(minutes: 10)))
      ..['old'] = (text: _one('Stale'), fetched: now.subtract(const Duration(hours: 2)));
    await _calendar(
      tester,
      web,
      store,
      files: {
        _file: json.encode({
          'calendars': [
            {'id': 'young', 'url': 'https://a.example/young.ics', 'name': 'Young', 'color': 'teal'},
            {'id': 'old', 'url': 'https://a.example/new.ics', 'name': 'Old', 'color': 'red'},
          ],
          'version': 1,
        }),
      },
    );
    final titles = calState(tester).on(DateTime(2026, 12, 1)).map((o) => o.event.title);
    expect(titles, containsAll(['Kept', 'Fresh']));
    expect(titles, isNot(contains('Stale')));
    expect(web.asked.map((u) => '$u'), ['https://a.example/new.ics']);
    expect(calState(tester).calendarOf('feed:young').color, 'teal');
  });

  testWidgets(
    'a hold on a subscription: Refresh, Rename…, Color, Unsubscribe…; entries it can’t read kept',
    (tester) async {
      final web = _Web(), store = _Store();
      store.kept['uni'] = (text: _timetable, fetched: now);
      final odd = {'id': 'no-link', 'note': 'kept as it is'};
      await _calendar(
        tester,
        web,
        store,
        files: {
          _file: json.encode({
            'calendars': [
              {'id': 'uni', 'url': 'https://uni.example/timetable.ics', 'name': 'Uni', 'color': 'purple'},
              odd,
            ],
            'version': 1,
          }),
        },
      );
      expect(web.asked, isEmpty, reason: 'its copy is young');

      await _hold(tester, 'calendar-feed:uni', 'refresh-feed');
      expect(web.asked, hasLength(1));

      await _hold(tester, 'calendar-feed:uni', 'rename-subscription');
      await tester.enterText(field('name-field'), 'Lectures');
      await press(tester, key('name-done'));
      await _hold(tester, 'calendar-feed:uni', 'calendar-color');
      await press(tester, key('set-green'));
      var file = (await _subscriptions(tester))!;
      expect(file['calendars'], [
        {'color': 'green', 'id': 'uni', 'name': 'Lectures', 'url': 'https://uni.example/timetable.ics'},
        odd,
      ]);
      expect(inSide(find.text('Lectures')), findsOneWidget);

      await _hold(tester, 'calendar-feed:uni', 'unsubscribe');
      await press(tester, key('unsubscribe-confirm'));
      file = (await _subscriptions(tester))!;
      expect(file['calendars'], [odd]);
      expect(store.kept, isEmpty, reason: 'its copy goes with it');
      expect(calState(tester).events.where((e) => e.calendar == 'feed:uni'), isEmpty);
    },
  );

  testWidgets("a subscribed event's details: no Edit, Delete or Open Note; read-only said", (tester) async {
    final web = _Web(), store = _Store();
    store.kept['uni'] = (text: _timetable, fetched: now);
    await _calendar(
      tester,
      web,
      store,
      files: {
        _file: json.encode({
          'calendars': [
            {'id': 'uni', 'url': 'https://uni.example/timetable.ics', 'name': 'Uni', 'color': 'purple'},
          ],
        }),
      },
      size: phone,
    );
    await tap(tester, inPage(key('event-Algebra')).first);
    expect(key('event-detail'), findsOneWidget);
    expect(find.text('Subscribed · Uni'), findsOneWidget);
    expect(key('detail-subscribed'), findsOneWidget);
    for (final k in ['detail-edit', 'detail-delete', 'detail-note']) {
      expect(key(k), findsNothing, reason: k);
    }
  });

  test('an id that is no plain name is no subscription, and reaches no file outside the folder', () async {
    final dir = Directory.systemTemp.createTempSync('feeds');
    addTearDown(() => dir.deleteSync(recursive: true));
    final outside = File('${dir.path}/profile')..writeAsStringSync('mine');
    File('${dir.path}/other.ics').writeAsStringSync('mine');
    final store = FileFeedStore('${dir.path}/feeds');
    for (final id in ['../other', '../profile\u0000', 'a/b', r'..\other', '..', 'a\n', '']) {
      expect(Subscription.fromJson({'id': id, 'url': 'https://uni.example/a.ics'}), isNull, reason: id);
      await expectLater(store.write(id, _timetable, now), throwsArgumentError, reason: id);
      await expectLater(store.read(id), throwsArgumentError, reason: id);
      await expectLater(store.delete(id), throwsArgumentError, reason: id);
    }
    expect(outside.readAsStringSync(), 'mine');
    expect(File('${dir.path}/other.ics').readAsStringSync(), 'mine');
    expect(Subscription.fromJson({'id': 'q8f3k2', 'url': 'https://uni.example/a.ics'}), isNotNull);
  });

  test("the device's copies: a feed's text and when it was fetched, in its own file", () async {
    final dir = Directory.systemTemp.createTempSync('feeds');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = FileFeedStore('${dir.path}/feeds');
    expect(await store.read('a'), isNull);
    final at = DateTime(2026, 11, 30, 9, 15);
    await store.write('a', _timetable, at);
    final kept = (await store.read('a'))!;
    expect((kept.text, kept.fetched.difference(at).inSeconds.abs() <= 1), (_timetable, true));
    await store.delete('a');
    await store.delete('a');
    expect(await store.read('a'), isNull);
  });
}
