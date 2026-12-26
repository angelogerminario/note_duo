// What a user reads when the server or the way to it fails: always a DavFailure in words, never
// a raw socket error.
import 'dart:io';

import 'package:caldav/caldav.dart';
import 'package:test/test.dart';

void main() {
  late HttpServer server;
  late CalDavClient client;
  late Uri uri;

  /// A server that answers every request with [answer].
  Future<void> serve(Future<void> Function(HttpRequest request) answer, {Duration? timeout}) async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      try {
        await answer(request);
      } on Object {
        // The client went away.
      }
    });
    uri = Uri.parse('http://127.0.0.1:${server.port}/');
    client = CalDavClient(user: 'ana', password: 'secret', timeout: timeout ?? const Duration(seconds: 10));
    addTearDown(() async {
      client.close();
      await server.close(force: true);
    });
  }

  Future<void> status(HttpRequest request, int code, [String body = '']) async {
    request.response
      ..statusCode = code
      ..write(body);
    await request.response.close();
  }

  Matcher fails(String words, {int? code}) => throwsA(
    isA<DavFailure>()
        .having((e) => e.message, 'message', contains(words))
        .having((e) => e.status, 'status', code)
        .having((e) => '$e', 'toString', contains(words)),
  );

  test('nothing listening: no connection', () async {
    final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = free.port;
    await free.close();
    client = CalDavClient(user: 'ana', password: 'secret');
    addTearDown(client.close);
    await expectLater(client.discover(Uri.parse('http://127.0.0.1:$port/')), fails('No connection'));
  });

  test('a server that never answers: it took too long', () async {
    await serve(
      (_) => Future<void>.delayed(const Duration(seconds: 30)),
      timeout: const Duration(milliseconds: 200),
    );
    await expectLater(client.calendars(uri), fails('took too long'));
  });

  test('the connection cut while it answers', () async {
    await serve((request) async {
      final socket = await request.response.detachSocket(writeHeaders: false);
      socket.write('HTTP/1.1 207 Multi-Status\r\nContent-Length: 500\r\n\r\n<half');
      await socket.flush();
      socket.destroy();
    });
    await expectLater(client.calendars(uri), throwsA(isA<DavFailure>()));
  });

  test('https to a server that doesn’t speak it: not secure', () async {
    await serve((request) => status(request, 200));
    await expectLater(client.calendars(uri.replace(scheme: 'https')), throwsA(isA<DavFailure>()));
  });

  test('sent around in circles: it gives up', () async {
    var requests = 0;
    await serve((request) async {
      requests++;
      request.response.headers.set(HttpHeaders.locationHeader, '/');
      await status(request, 302);
    });
    await expectLater(client.calendars(uri), fails('too many times'));
    expect(requests, lessThan(10));
  });

  test('sent to plain http on another machine: the password doesn’t follow', () async {
    await serve((request) async {
      request.response.headers.set(HttpHeaders.locationHeader, 'http://calendar.example.com/');
      await status(request, 301);
    });
    await expectLater(client.calendars(uri), fails('https'));
  });

  for (final (code, words) in const [
    (401, 'password is wrong'),
    (403, 'doesn’t allow'),
    (404, 'Not found'),
    (507, 'full'),
    (500, 'The server said 500'),
  ]) {
    test('status $code, in words, for a read, a write and a delete', () async {
      await serve((request) => status(request, code));
      await expectLater(client.calendars(uri), fails(words, code: code));
      await expectLater(client.put(uri.resolve('a.ics'), 'text'), fails(words, code: code));
      if (code != 404) {
        await expectLater(client.delete(uri.resolve('a.ics')), fails(words, code: code));
      } else {
        await client.delete(uri.resolve('a.ics')); // gone already
      }
    });
  }

  test('an answer that isn’t XML (a network’s sign-in page) is a failure in words', () async {
    await serve((request) => status(request, 207, '<html><p>Sign in to the Wi-Fi<br></html>'));
    await expectLater(client.calendars(uri), fails('can’t be read', code: 207));
    await expectLater(client.multiget(uri, [uri.resolve('a.ics')]), fails('can’t be read', code: 207));
  });

  test('a web page at the address: no account here', () async {
    await serve((request) => status(request, 207, 'hello'));
    await expectLater(client.discover(uri), fails('No calendar account'));
  });

  test('a calendar without a name takes its address’s last part', () async {
    await serve(
      (request) => status(
        request,
        207,
        '<d:multistatus xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav"><d:response>'
        '<d:href>/cal/My%20Work/</d:href><d:propstat><d:prop><d:resourcetype><d:collection/><c:calendar/>'
        '</d:resourcetype></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>'
        '</d:multistatus>',
      ),
    );
    final found = await client.calendars(uri);
    expect(found.single.name, 'My Work');
    expect(found.single.writable, isTrue);
  });

  test('the password goes to no other server, by a redirect or an address in an answer', () async {
    const there = 'https://dav.example.org/';
    await serve((request) async {
      request.response.headers.set('location', there);
      await status(request, 302);
    });
    await expectLater(client.discover(uri), fails('sends you on to dav.example.org'));
    await serve(
      (request) => status(
        request,
        207,
        '<d:multistatus xmlns:d="DAV:"><d:response><d:href>/</d:href><d:propstat><d:prop>'
        '<d:current-user-principal><d:href>$there</d:href></d:current-user-principal>'
        '</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response></d:multistatus>',
      ),
    );
    await expectLater(client.discover(uri), fails('sends you on to dav.example.org'));
  });

  test('hosts of one domain belong together', () {
    expect(sameSite('caldav.icloud.com', 'p12-caldav.icloud.com'), isTrue);
    expect(sameSite('example.com', 'dav.Example.com'), isTrue);
    expect(sameSite('a.co.uk', 'b.co.uk'), isFalse);
    expect(sameSite('dav.a.co.uk', 'a.co.uk'), isTrue);
    expect(sameSite('example.com', 'example.org'), isFalse);
    expect(sameSite('localhost', '127.0.0.1'), isTrue);
    expect(sameSite('example.com', 'localhost'), isFalse);
    expect(sameSite('10.0.0.1', '9.0.0.1'), isFalse);
  });
}
