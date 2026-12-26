import 'dart:convert';
import 'dart:io';

/// A calendar of a [FakeCalDav] account: its objects by file name, each with its ETag.
final class FakeCalendar {
  FakeCalendar(this.name, {this.color, this.writable = true, this.components = const ['VEVENT']});

  String name;
  final String? color;
  final bool writable;
  final List<String> components;
  final objects = <String, ({String etag, String text})>{};
  var _version = 1, _etags = 0;

  String get ctag => 'ctag-$_version';

  /// [text] kept as [file] (an `.ics` name), as another app would; its new ETag.
  String put(String file, String text) {
    final etag = '"e${++_etags}"';
    objects[file] = (etag: etag, text: text);
    _version++;
    return etag;
  }

  void remove(String file) {
    if (objects.remove(file) != null) _version++;
  }
}

/// How the server answers a PROPFIND at its root: with the principal (iCloud), a web page
/// (Nextcloud: the client goes to `/.well-known/caldav`), or not at all.
enum FakeRoot { dav, webPage, missing }

/// A small CalDAV server in memory on this machine (RFC 4791's parts a client uses): the
/// well-known address, a principal, a calendar home with [calendars], calendar-query and
/// multiget REPORTs (every object: no time filter), PUT and DELETE with ETags, Basic sign-in.
/// The calendar home is named by an absolute address on `127.0.0.1` while the server is
/// reached at `localhost`, as iCloud's is on another host.
final class FakeCalDav {
  FakeCalDav._(this._server, this.user, this.password, this.root);

  static Future<FakeCalDav> start({
    String user = 'ana',
    String password = 'secret',
    FakeRoot root = FakeRoot.dav,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final fake = FakeCalDav._(server, user, password, root);
    server.listen(fake._handle);
    return fake;
  }

  final HttpServer _server;
  final String user, password;
  final FakeRoot root;

  /// The account's calendars by their path segment.
  final calendars = <String, FakeCalendar>{};

  /// Every request, as `METHOD /path`, and the bodies sent.
  final requests = <String>[], bodies = <String>[];

  Uri get uri => Uri.parse('http://localhost:${_server.port}/');
  String get _home => '/dav/calendars/$user/';
  Uri calendarUri(String slug) => Uri.parse('http://127.0.0.1:${_server.port}$_home$slug/');

  Future<void> stop() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path, method = request.method;
    final body = await utf8.decodeStream(request);
    requests.add('$method $path');
    if (body.isNotEmpty) bodies.add(body);
    final response = request.response;
    try {
      if (path == '/.well-known/caldav') return _redirect(response, '/dav/');
      final auth = request.headers.value(HttpHeaders.authorizationHeader);
      if (auth != 'Basic ${base64.encode(utf8.encode('$user:$password'))}') {
        response.headers.set(HttpHeaders.wwwAuthenticateHeader, 'Basic realm="fake"');
        return _status(response, 401);
      }
      if (method == 'PROPFIND') return _propfind(response, path, request.headers.value('depth'));
      if (method == 'REPORT') return _report(response, path, body);
      if (method == 'PUT') return _put(request, response, path, body);
      if (method == 'DELETE') return _delete(request, response, path);
      return _status(response, 405);
    } finally {
      await response.close();
    }
  }

  void _redirect(HttpResponse r, String to) {
    r.statusCode = 301;
    r.headers.set(HttpHeaders.locationHeader, to);
  }

  void _status(HttpResponse r, int status) => r.statusCode = status;

  void _propfind(HttpResponse r, String path, String? depth) {
    final principal = '/dav/principals/$user/';
    if (path == '/' && root != FakeRoot.dav) {
      if (root == FakeRoot.missing) return _status(r, 404);
      r.headers.contentType = ContentType.html;
      r.write('<!doctype html><title>Sign in</title>');
      return;
    }
    if (path == '/' || path == '/dav/') {
      return _multi(r, [
        _response(path, '<d:current-user-principal><d:href>$principal</d:href></d:current-user-principal>'),
      ]);
    }
    if (path == principal) {
      final home = 'http://127.0.0.1:${_server.port}$_home';
      return _multi(r, [
        _response(path, '<c:calendar-home-set><d:href>$home</d:href></c:calendar-home-set>'),
      ]);
    }
    if (path == _home) {
      return _multi(r, [
        _response(
          path,
          '<d:resourcetype><d:collection/></d:resourcetype><d:displayname>Home</d:displayname>',
        ),
        if (depth == '1')
          for (final MapEntry(key: slug, value: c) in calendars.entries)
            _response(
              '$_home$slug/',
              '<d:resourcetype><d:collection/><c:calendar/></d:resourcetype>'
                  '<d:displayname>${_escape(c.name)}</d:displayname>'
                  '${c.color == null ? '' : '<a:calendar-color>${c.color}</a:calendar-color>'}'
                  '<c:supported-calendar-component-set>'
                  '${[for (final comp in c.components) '<c:comp name="$comp"/>'].join()}'
                  '</c:supported-calendar-component-set>'
                  '<cs:getctag>${c.ctag}</cs:getctag>'
                  '<d:current-user-privilege-set><d:privilege><d:read/></d:privilege>'
                  '${c.writable ? '<d:privilege><d:write/></d:privilege>' : ''}'
                  '</d:current-user-privilege-set>',
              missing: '<a:calendar-order/>',
            ),
      ]);
    }
    _status(r, 404);
  }

  void _report(HttpResponse r, String path, String body) {
    final (slug, _) = _split(path);
    final c = calendars[slug];
    if (c == null) return _status(r, 404);
    final wanted = body.contains('calendar-multiget')
        ? {
            for (final m in RegExp(r'<d:href>([^<]+)</d:href>').allMatches(body))
              Uri.parse(m[1]!).pathSegments.last,
          }
        : null;
    _multi(r, [
      for (final MapEntry(key: file, value: o) in c.objects.entries)
        if (wanted == null || wanted.contains(file))
          _response(
            '$_home$slug/$file',
            '<d:getetag>${_escape(o.etag)}</d:getetag><c:calendar-data>${_escape(o.text)}</c:calendar-data>',
          ),
    ]);
  }

  void _put(HttpRequest q, HttpResponse r, String path, String body) {
    final (slug, file) = _split(path);
    final c = calendars[slug];
    if (c == null || file == null) return _status(r, 404);
    if (!c.writable) return _status(r, 403);
    final now = c.objects[file];
    final match = q.headers.value('if-match'), none = q.headers.value('if-none-match');
    if ((none == '*' && now != null) || (match != null && match != now?.etag)) return _status(r, 412);
    r.headers.set('etag', c.put(file, body));
    _status(r, now == null ? 201 : 204);
  }

  void _delete(HttpRequest q, HttpResponse r, String path) {
    final (slug, file) = _split(path);
    final c = calendars[slug];
    final now = file == null ? null : c?.objects[file];
    if (c == null || now == null) return _status(r, 404);
    final match = q.headers.value('if-match');
    if (match != null && match != now.etag) return _status(r, 412);
    c.remove(file!);
    _status(r, 204);
  }

  (String?, String?) _split(String path) {
    if (!path.startsWith(_home)) return (null, null);
    final parts = path.substring(_home.length).split('/');
    return (parts.first, parts.length > 1 && parts[1].isNotEmpty ? parts[1] : null);
  }

  void _multi(HttpResponse r, List<String> responses) {
    r.statusCode = 207;
    r.headers.contentType = ContentType('application', 'xml', charset: 'utf-8');
    r.write(
      '<?xml version="1.0" encoding="utf-8"?>\n'
      '<d:multistatus xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav" '
      'xmlns:cs="http://calendarserver.org/ns/" xmlns:a="http://apple.com/ns/ical/">'
      '${responses.join()}</d:multistatus>',
    );
  }

  String _response(String href, String props, {String? missing}) =>
      '<d:response><d:href>$href</d:href>'
      '<d:propstat><d:prop>$props</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat>'
      '${missing == null ? '' : '<d:propstat><d:prop>$missing</d:prop><d:status>HTTP/1.1 404 Not Found</d:status></d:propstat>'}'
      '</d:response>';

  static String _escape(String s) =>
      s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
}
