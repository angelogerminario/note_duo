import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/web_fetch.dart';

void main() {
  test('a redirect never leaves https, nor for anything but a web address', () {
    final at = Uri.parse('https://example.com/a/b');
    expect(redirected(at, 'c', secureOnly: true), Uri.parse('https://example.com/a/c'));
    expect(
      redirected(Uri.parse('http://example.com/'), 'http://example.org/', secureOnly: false).host,
      'example.org',
    );
    for (final (from, to, secureOnly) in [
      ('https://example.com/', 'http://example.com/', true),
      ('https://example.com/', 'http://example.com/', false),
      ('http://example.com/', 'file:///etc/hosts', false),
    ]) {
      expect(
        () => redirected(Uri.parse(from), to, secureOnly: secureOnly),
        throwsA(isA<WebFetchFailure>()),
        reason: '$from → $to',
      );
    }
  });

  test('redirects are followed, not without end', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final path = request.uri.path;
      if (path == '/end') {
        request.response.write('here');
      } else {
        await request.response.redirect(Uri.parse(path == '/start' ? '/end' : '/loop'));
        return;
      }
      await request.response.close();
    });
    final base = Uri.parse('http://127.0.0.1:${server.port}/');
    expect(String.fromCharCodes(await fetchWeb(base.resolve('start'), secureOnly: false)), 'here');
    await expectLater(fetchWeb(base.resolve('loop'), secureOnly: false), throwsA(isA<WebFetchFailure>()));
  });
}
