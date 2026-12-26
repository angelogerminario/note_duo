import 'models.dart';

/// What the app asks of a CalDAV account (`CalDavClient` over the network; `MemoryCalDav` in
/// `package:caldav/testing.dart` for tests without one).
abstract interface class CalDav {
  /// Where [server]'s account keeps its calendars.
  Future<DavAccountHome> discover(Uri server);

  /// The event calendars in [home].
  Future<List<DavCalendar>> calendars(Uri home);

  /// [calendar]'s events that overlap [from]–[to].
  Future<List<DavObject>> events(Uri calendar, DateTime from, DateTime to);

  /// The events at [hrefs], in [calendar].
  Future<List<DavObject>> multiget(Uri calendar, Iterable<Uri> hrefs);

  /// [text] written at [object] over version [etag] (null: a new object); its new ETag.
  Future<String?> put(Uri object, String text, {String? etag});

  /// [object] taken away, if still at version [etag].
  Future<void> delete(Uri object, {String? etag});

  void close();
}
