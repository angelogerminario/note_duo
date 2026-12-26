import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:xml/xml.dart';

import 'api.dart';
import 'dav_xml.dart';
import 'failure.dart';
import 'models.dart';

/// A server's answer: its status, body, ETag, and the address that gave it (after redirects).
typedef DavReply = ({int status, String body, String? etag, Uri uri});

/// The address a user typed for a CalDAV server: https when it names none, `/` when it has no
/// path; null for one that isn't a web address.
Uri? davServer(String text) {
  var t = text.trim();
  if (t.isEmpty) return null;
  if (!t.contains('://')) t = 'https://$t';
  final uri = Uri.tryParse(t);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http') || uri.host.isEmpty) return null;
  return uri.path.isEmpty ? uri.replace(path: '/') : uri;
}

/// An account on a CalDAV server, signed in with its user name and (app) password over https
/// (Basic): finds its calendars ([discover], [calendars]), reads their events ([events],
/// [multiget]), writes them back guarded by their ETags ([put], [delete]). Plain http only to
/// this machine (tests).
final class CalDavClient implements CalDav {
  CalDavClient({
    required this.user,
    required String password,
    HttpClient? http,
    this.timeout = const Duration(seconds: 30),
  }) : _auth = 'Basic ${base64.encode(utf8.encode('$user:$password'))}',
       _http =
           http ??
           (HttpClient()
             ..connectionTimeout = const Duration(seconds: 20)
             ..userAgent = 'NoteDuo');

  final String user;
  final String _auth;
  final HttpClient _http;

  /// The host first asked (the one typed, or where the account was found): the password goes to no other
  /// ([sameSite]), whatever an answer names.
  String? _own;
  final Duration timeout;

  /// The most an answer may be: a year of a busy calendar is a few MB.
  static const maxBody = 50 << 20;

  @override
  void close() => _http.close(force: true);

  /// Where [server]'s account keeps its calendars (RFC 6764 §6): the principal named at the
  /// address itself, else at its `/.well-known/caldav`; then the principal's calendar home.
  @override
  Future<DavAccountHome> discover(Uri server) async {
    Uri? principal;
    for (final at in [server, server.resolve('/.well-known/caldav')]) {
      try {
        final found = await _propfind(at, [(davNs, 'current-user-principal')], depth: '0');
        principal = found.map((r) => r.hrefIn(davNs, 'current-user-principal')).nonNulls.firstOrNull;
        if (principal != null) break;
      } on DavFailure catch (e) {
        // A wrong password or no connection; else (a web page there) the well-known address.
        if (e.status == 401 || e.status == null) rethrow;
      }
    }
    if (principal == null) throw const DavFailure('No calendar account was found at this address.');
    final found = await _propfind(principal, [(calNs, 'calendar-home-set')], depth: '0');
    final home = found.map((r) => r.hrefIn(calNs, 'calendar-home-set')).nonNulls.firstOrNull;
    if (home == null) throw const DavFailure('The account has no calendars on this server.');
    return DavAccountHome(principal: principal, home: home);
  }

  /// The event calendars in [home] (a task list or an inbox left out).
  @override
  Future<List<DavCalendar>> calendars(Uri home) async {
    final found = await _propfind(home, const [
      (davNs, 'resourcetype'),
      (davNs, 'displayname'),
      (appleNs, 'calendar-color'),
      (appleNs, 'calendar-order'),
      (calNs, 'supported-calendar-component-set'),
      (csNs, 'getctag'),
      (davNs, 'sync-token'),
      (davNs, 'current-user-privilege-set'),
    ], depth: '1');
    return [
      for (final r in found)
        if (r.prop(davNs, 'resourcetype')?.getElement('calendar', namespace: calNs) != null &&
            _holdsEvents(r))
          DavCalendar(
            uri: r.href,
            name: r.text(davNs, 'displayname') ?? _lastSegment(r.href),
            color: davColor(r.text(appleNs, 'calendar-color')),
            ctag: r.text(csNs, 'getctag'),
            syncToken: r.text(davNs, 'sync-token'),
            writable: _writable(r),
            order: int.tryParse(r.text(appleNs, 'calendar-order') ?? ''),
          ),
    ];
  }

  /// [calendar]'s events that overlap [from]–[to] (a series when any of its days does).
  @override
  Future<List<DavObject>> events(Uri calendar, DateTime from, DateTime to) async =>
      _objects(await _send('REPORT', calendar, body: eventsQuery(from, to), depth: '1'));

  /// The events at [hrefs], in [calendar].
  @override
  Future<List<DavObject>> multiget(Uri calendar, Iterable<Uri> hrefs) async =>
      _objects(await _send('REPORT', calendar, body: eventsMultiget(hrefs), depth: '1'));

  /// [text] written at [object]: over the version [etag] (refused with [DavChanged] when the
  /// server's is another), or a new one (refused when the name is taken). The new ETag, when
  /// the server gives it.
  @override
  Future<String?> put(Uri object, String text, {String? etag}) async {
    final reply = await _send(
      'PUT',
      object,
      body: text,
      contentType: 'text/calendar; charset=utf-8',
      headers: etag == null ? const {'If-None-Match': '*'} : {'If-Match': etag},
    );
    if (reply.status < 200 || reply.status >= 300) throw DavFailure.status(reply.status);
    return reply.etag;
  }

  /// [object] taken away, if still at version [etag]; one already gone is no failure.
  @override
  Future<void> delete(Uri object, {String? etag}) async {
    final reply = await _send('DELETE', object, headers: {'If-Match': ?etag});
    if (reply.status == 404) return;
    if (reply.status < 200 || reply.status >= 300) throw DavFailure.status(reply.status);
  }

  /// Where a new event with [uid] goes in [calendar].
  static Uri newObject(Uri calendar, String uid) {
    final name = uid.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '-');
    final base = calendar.path.endsWith('/') ? calendar : calendar.replace(path: '${calendar.path}/');
    return base.resolve('$name.ics');
  }

  // MARK: Requests

  List<DavObject> _objects(DavReply reply) {
    return [
      for (final r in _responses(reply))
        if (r.prop(calNs, 'calendar-data')?.innerText case final text? when text.trim().isNotEmpty)
          DavObject(uri: r.href, etag: r.text(davNs, 'getetag'), text: text),
    ];
  }

  Future<List<DavResponse>> _propfind(Uri uri, List<(String, String)> props, {required String depth}) async {
    final reply = await _send('PROPFIND', uri, body: propfind(props), depth: depth);
    return _responses(reply);
  }

  /// [reply]'s responses; [DavFailure] when it has none to read (a network's sign-in page).
  static List<DavResponse> _responses(DavReply reply) {
    if (reply.status != 207) throw DavFailure.status(reply.status);
    try {
      return readMultistatus(reply.body, reply.uri);
    } on FormatException {
      throw DavFailure('The server’s answer can’t be read.', status: reply.status);
    }
  }

  /// [method] on [uri], following redirects (never from https to http).
  Future<DavReply> _send(
    String method,
    Uri uri, {
    String? body,
    String? depth,
    String contentType = 'application/xml; charset=utf-8',
    Map<String, String> headers = const {},
  }) async {
    var at = uri;
    final own = _own ??= uri.host;
    for (var hop = 0; hop < 6; hop++) {
      _secure(at);
      if (!sameSite(own, at.host)) {
        throw DavFailure(
          'The server sends you on to ${at.host}. If you trust it, add the account with that address.',
        );
      }
      try {
        final request = await _http.openUrl(method, at).timeout(timeout);
        request.followRedirects = false;
        request.headers.set(HttpHeaders.authorizationHeader, _auth);
        if (depth != null) request.headers.set('Depth', depth);
        headers.forEach(request.headers.set);
        if (body != null) {
          request.headers.contentType = ContentType.parse(contentType);
          request.add(utf8.encode(body));
        }
        final response = await request.close().timeout(timeout);
        final text = await _read(response);
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (const {301, 302, 307, 308}.contains(response.statusCode) && location != null) {
          final next = at.resolve(location);
          if (at.scheme == 'https' && next.scheme != 'https') {
            throw const DavFailure('The server sent the request to an address that isn’t secure.');
          }
          at = next;
          continue;
        }
        return (status: response.statusCode, body: text, etag: response.headers.value('etag'), uri: at);
      } on TimeoutException {
        throw const DavFailure('The server took too long.');
      } on SocketException {
        throw const DavFailure('No connection to the server.');
      } on HandshakeException {
        throw const DavFailure('The server’s connection isn’t secure.');
      } on HttpException catch (e) {
        throw DavFailure(e.message);
      }
    }
    throw const DavFailure('The server sent the request on too many times.');
  }

  Future<String> _read(HttpClientResponse response) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(timeout)) {
      bytes.add(chunk);
      if (bytes.length > maxBody) throw const DavFailure('The server’s answer is too big.');
    }
    return utf8.decode(bytes.takeBytes(), allowMalformed: true);
  }

  /// Only https carries the password, but to this machine.
  static void _secure(Uri uri) {
    if (uri.scheme == 'https') return;
    if (uri.scheme == 'http' && const {'localhost', '127.0.0.1', '::1'}.contains(uri.host)) return;
    throw const DavFailure('The server’s address must start with https.');
  }
}

/// Whether hosts [a] and [b] belong together: the same, or under one domain (iCloud's calendars are on
/// `p12-caldav.icloud.com`). A country's shared ending (`co.uk`) is no domain.
bool sameSite(String a, String b) {
  a = a.toLowerCase();
  b = b.toLowerCase();
  const here = {'localhost', '127.0.0.1', '::1'};
  if (a == b || (here.contains(a) && here.contains(b))) return true;
  String? domain(String host) {
    if (InternetAddress.tryParse(host) != null) return null;
    final parts = host.split('.');
    final shared = parts.length > 1 && parts.last.length == 2 && parts[parts.length - 2].length <= 3;
    final needed = shared ? 3 : 2;
    return parts.length < needed ? null : parts.sublist(parts.length - needed).join('.');
  }

  final mine = domain(a);
  return mine != null && mine == domain(b);
}

/// Apple's `calendar-color` (`#RRGGBB` or `#RRGGBBAA`) as ARGB.
int? davColor(String? text) {
  final m = RegExp(r'^#?([0-9A-Fa-f]{6})([0-9A-Fa-f]{2})?$').firstMatch(text?.trim() ?? '');
  if (m == null) return null;
  return int.parse('${m[2] ?? 'FF'}${m[1]}', radix: 16);
}

bool _holdsEvents(DavResponse r) {
  final set = r.prop(calNs, 'supported-calendar-component-set');
  if (set == null) return true;
  return set
      .findElements('comp', namespace: calNs)
      .any((c) => c.getAttribute('name')?.toUpperCase() == 'VEVENT');
}

bool _writable(DavResponse r) {
  final set = r.prop(davNs, 'current-user-privilege-set');
  if (set == null) return true;
  return set.descendantElements.any(
    (e) => e.namespaceUri == davNs && const {'write', 'write-content', 'all'}.contains(e.localName),
  );
}

String _lastSegment(Uri uri) {
  final parts = uri.pathSegments.where((s) => s.isNotEmpty);
  return parts.isEmpty ? uri.host : Uri.decodeComponent(parts.last);
}
