/// A CalDAV client (RFC 4791, discovery by RFC 6764): an account's calendars, their events as
/// iCalendar text with their ETags, and writes guarded by them. Pure Dart over `dart:io`.
library;

export 'src/api.dart';
export 'src/client.dart';
export 'src/dav_xml.dart' show DavResponse, readMultistatus;
export 'src/failure.dart';
export 'src/models.dart';
