/// Test support for CalDAV, for this package's tests and the app's: a small CalDAV server in
/// memory behind a Dart `HttpServer` (discovery, calendars, events, writes with ETags).
library;

export 'src/testing/fake_server.dart';
export 'src/testing/memory_caldav.dart';
