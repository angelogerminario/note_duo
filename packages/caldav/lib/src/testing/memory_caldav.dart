import '../api.dart';
import '../failure.dart';
import '../models.dart';
import 'fake_server.dart' show FakeCalendar;

/// A CalDAV account in memory, for tests that can't wait on a socket (widget tests): the same
/// [FakeCalendar]s as `FakeCalDav`'s, reached at `https://dav.example.com/`, its answers at once.
/// [failure], when set, is what every call throws (no connection, a wrong password).
final class MemoryCalDav implements CalDav {
  MemoryCalDav({this.user = 'ana', this.password = 'secret'});

  final String user, password;
  final bySlug = <String, FakeCalendar>{};
  DavFailure? failure;

  /// Every call, as `method path`.
  final calls = <String>[];

  static final server = Uri.parse('https://dav.example.com/');
  Uri get home => server.resolve('/calendars/$user/');
  Uri calendarUri(String slug) => home.resolve('$slug/');

  /// A client for [user] with [password]: one that isn't the account's is refused (401).
  CalDav signIn(String user, String password) =>
      user == this.user && password == this.password ? this : _Refused();

  void _call(String method, Uri uri) {
    calls.add('$method ${uri.path}');
    if (failure case final f?) throw f;
  }

  (FakeCalendar, String)? _object(Uri object) {
    final segments = object.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length < 2) return null;
    final calendar = bySlug[segments[segments.length - 2]];
    return calendar == null ? null : (calendar, segments.last);
  }

  @override
  Future<DavAccountHome> discover(Uri server) async {
    _call('PROPFIND', server);
    return DavAccountHome(principal: MemoryCalDav.server.resolve('/principals/$user/'), home: home);
  }

  @override
  Future<List<DavCalendar>> calendars(Uri home) async {
    _call('PROPFIND', home);
    return [
      for (final MapEntry(key: slug, value: c) in bySlug.entries)
        if (c.components.contains('VEVENT'))
          DavCalendar(
            uri: calendarUri(slug),
            name: c.name,
            color: c.color == null ? null : int.parse('FF${c.color!.substring(1, 7)}', radix: 16),
            ctag: c.ctag,
            writable: c.writable,
          ),
    ];
  }

  @override
  Future<List<DavObject>> events(Uri calendar, DateTime from, DateTime to) async {
    _call('REPORT', calendar);
    final c = bySlug[calendar.pathSegments.where((s) => s.isNotEmpty).last];
    if (c == null) throw DavFailure.status(404);
    return [
      for (final MapEntry(key: file, value: o) in c.objects.entries)
        DavObject(uri: calendar.resolve(file), etag: o.etag, text: o.text),
    ];
  }

  @override
  Future<List<DavObject>> multiget(Uri calendar, Iterable<Uri> hrefs) async {
    final all = await events(calendar, DateTime(0), DateTime(9999));
    final wanted = {for (final h in hrefs) h.path};
    return [
      for (final o in all)
        if (wanted.contains(o.uri.path)) o,
    ];
  }

  @override
  Future<String?> put(Uri object, String text, {String? etag}) async {
    _call('PUT', object);
    final (calendar, file) = _object(object) ?? (throw DavFailure.status(409));
    if (!calendar.writable) throw DavFailure.status(403);
    final now = calendar.objects[file]?.etag;
    if (etag == null ? now != null : now != etag) throw const DavChanged();
    return calendar.put(file, text);
  }

  @override
  Future<void> delete(Uri object, {String? etag}) async {
    _call('DELETE', object);
    final (calendar, file) = _object(object) ?? (throw DavFailure.status(409));
    final now = calendar.objects[file]?.etag;
    if (now == null) return;
    if (!calendar.writable) throw DavFailure.status(403);
    if (etag != null && etag != now) throw const DavChanged();
    calendar.remove(file);
  }

  @override
  void close() {}
}

final class _Refused implements CalDav {
  Never _no() => throw DavFailure.status(401);
  @override
  Future<DavAccountHome> discover(Uri server) async => _no();
  @override
  Future<List<DavCalendar>> calendars(Uri home) async => _no();
  @override
  Future<List<DavObject>> events(Uri calendar, DateTime from, DateTime to) async => _no();
  @override
  Future<List<DavObject>> multiget(Uri calendar, Iterable<Uri> hrefs) async => _no();
  @override
  Future<String?> put(Uri object, String text, {String? etag}) async => _no();
  @override
  Future<void> delete(Uri object, {String? etag}) async => _no();
  @override
  void close() {}
}
