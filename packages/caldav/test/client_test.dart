import 'package:caldav/caldav.dart';
import 'package:caldav/testing.dart';
import 'package:test/test.dart';

const _event =
    'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:a1\r\nSUMMARY:Tea & cake\r\n'
    'DTSTART:20261202T150000Z\r\nDTEND:20261202T160000Z\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n';

void main() {
  late FakeCalDav server;
  late CalDavClient client;

  Future<void> start([FakeRoot root = FakeRoot.dav]) async {
    server = await FakeCalDav.start(root: root);
    server.calendars['home'] = FakeCalendar('Home', color: '#FF2968FF');
    server.calendars['shared'] = FakeCalendar('Team', writable: false);
    server.calendars['tasks'] = FakeCalendar('Reminders', components: const ['VTODO']);
    client = CalDavClient(user: 'ana', password: 'secret');
  }

  tearDown(() async {
    client.close();
    await server.stop();
  });

  test('the account at the address itself: its principal, then its home on another host', () async {
    await start();
    final home = await client.discover(server.uri);
    expect(home.principal.path, '/dav/principals/ana/');
    expect(home.home.host, '127.0.0.1', reason: 'an absolute address kept');
    expect(home.home.path, '/dav/calendars/ana/');
  });

  for (final root in [FakeRoot.webPage, FakeRoot.missing]) {
    test('the address answers with ${root.name}: the account through /.well-known/caldav', () async {
      await start(root);
      final home = await client.discover(server.uri);
      expect(home.home.path, '/dav/calendars/ana/');
      expect(server.requests, contains('PROPFIND /.well-known/caldav'));
    });
  }

  test('a wrong password says so, and tries nothing more', () async {
    await start();
    client = CalDavClient(user: 'ana', password: 'nope');
    await expectLater(
      client.discover(server.uri),
      throwsA(isA<DavFailure>().having((e) => e.status, 'status', 401)),
    );
    expect(server.requests, ['PROPFIND /']);
  });

  test('the event calendars, their names, colours, versions and whether they can be written', () async {
    await start();
    final list = await client.calendars((await client.discover(server.uri)).home);
    expect([for (final c in list) c.name], ['Home', 'Team'], reason: 'the task list left out');
    final home = list.first;
    expect(home.uri, server.calendarUri('home'));
    expect(home.color, 0xFFFF2968);
    expect(home.ctag, 'ctag-1');
    expect(home.version, 'ctag-1');
    expect(home.writable, isTrue);
    expect(list.last.writable, isFalse);
    expect(list.last.color, isNull);
  });

  test('events between two times: the query names them in UTC; text and ETag read back', () async {
    await start();
    server.calendars['home']!.put('a1.ics', _event);
    final events = await client.events(
      server.calendarUri('home'),
      DateTime.utc(2026, 11, 1),
      DateTime.utc(2027, 1, 1, 12, 30),
    );
    expect(server.bodies.last, contains('<c:time-range start="20261101T000000Z" end="20270101T123000Z"/>'));
    expect(events, hasLength(1));
    expect(events.single.text, contains('SUMMARY:Tea & cake'));
    expect(events.single.etag, '"e1"');
    expect(events.single.uri.path, '/dav/calendars/ana/home/a1.ics');
  });

  test('multiget: only the events asked for', () async {
    await start();
    final home = server.calendars['home']!
      ..put('a1.ics', _event)
      ..put('b2.ics', _event.replaceAll('a1', 'b2'));
    final at = server.calendarUri('home');
    final got = await client.multiget(at, [at.resolve('b2.ics')]);
    expect([for (final o in got) o.uri.pathSegments.last], ['b2.ics']);
    expect(home.objects, hasLength(2));
  });

  test('writes go by ETag: a new name taken or a stale version is refused, not overwritten', () async {
    await start();
    final at = CalDavClient.newObject(server.calendarUri('home'), 'a1@noteduo');
    expect(at.pathSegments.last, 'a1-noteduo.ics');
    final first = await client.put(at, _event);
    expect(first, isNotNull);
    expect(server.calendars['home']!.ctag, 'ctag-2', reason: 'the calendar’s version moved');
    await expectLater(client.put(at, _event), throwsA(isA<DavChanged>()));
    final second = await client.put(at, _event.replaceAll('Tea', 'Coffee'), etag: first);
    expect(second, isNot(first));
    await expectLater(client.put(at, _event, etag: first), throwsA(isA<DavChanged>()));
    expect(server.calendars['home']!.objects['a1-noteduo.ics']!.text, contains('Coffee'));

    await expectLater(client.delete(at, etag: first), throwsA(isA<DavChanged>()));
    await client.delete(at, etag: second);
    expect(server.calendars['home']!.objects, isEmpty);
    await client.delete(at, etag: second); // already gone: no failure
  });

  test('a read-only calendar refuses a write', () async {
    await start();
    await expectLater(
      client.put(CalDavClient.newObject(server.calendarUri('shared'), 'x'), _event),
      throwsA(isA<DavFailure>().having((e) => e.status, 'status', 403)),
    );
  });

  test('the password only over https (but to this machine)', () async {
    await start();
    await expectLater(
      client.discover(Uri.parse('http://calendar.example.com/')),
      throwsA(isA<DavFailure>().having((e) => e.message, 'message', contains('https'))),
    );
  });

  test('a typed address: https unless it says, a path of its own', () {
    expect(davServer('caldav.icloud.com').toString(), 'https://caldav.icloud.com/');
    expect(
      davServer(' https://cloud.example.com/remote.php/dav ').toString(),
      'https://cloud.example.com/remote.php/dav',
    );
    expect(davServer('ftp://x'), isNull);
    expect(davServer(''), isNull);
  });

  test('Apple’s colours: with or without their alpha', () {
    expect(davColor('#0E61B9FF'), 0xFF0E61B9);
    expect(davColor('#0E61B980'), 0x800E61B9);
    expect(davColor('0E61B9'), 0xFF0E61B9);
    expect(davColor('blue'), isNull);
  });

  test('the account in memory answers as the server does: sign-in, calendars, ETag writes', () async {
    final memory = MemoryCalDav()..bySlug['home'] = FakeCalendar('Home', color: '#FF2968FF');
    await expectLater(memory.signIn('ana', 'nope').calendars(memory.home), throwsA(isA<DavFailure>()));
    final dav = memory.signIn('ana', 'secret');
    final home = (await dav.discover(MemoryCalDav.server)).home;
    final [calendar] = await dav.calendars(home);
    expect((calendar.name, calendar.color), ('Home', 0xFFFF2968));
    final at = CalDavClient.newObject(calendar.uri, 'x');
    final etag = await dav.put(at, _event);
    await expectLater(dav.put(at, _event), throwsA(isA<DavChanged>()));
    expect((await dav.events(calendar.uri, DateTime(2026), DateTime(2027))).single.etag, etag);
    await dav.delete(at, etag: etag);
    expect(memory.bySlug['home']!.objects, isEmpty);
  });
}
