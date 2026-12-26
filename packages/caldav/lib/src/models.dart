/// An account's calendar collection (RFC 4791 §4.2) as its server lists it.
final class DavCalendar {
  const DavCalendar({
    required this.uri,
    required this.name,
    this.color,
    this.ctag,
    this.syncToken,
    this.writable = true,
    this.order,
  });

  /// The collection's address (ends with `/`).
  final Uri uri;

  /// Its `displayname`; the last part of its path without one.
  final String name;

  /// Apple's `calendar-color` as ARGB, if the server keeps one.
  final int? color;

  /// What changes whenever anything in it does (`getctag`, Apple's), and the sync token
  /// (RFC 6578): unchanged, nothing needs reading again.
  final String? ctag, syncToken;

  /// Whether this account may change its events (`current-user-privilege-set`; true when the
  /// server doesn't say).
  final bool writable;

  /// Apple's `calendar-order`: where the account's own apps list it.
  final int? order;

  /// What tells whether it changed: the ctag, else the sync token.
  String? get version => ctag ?? syncToken;

  @override
  String toString() => 'DavCalendar($name, $uri)';
}

/// One calendar object resource: an `.ics` holding one event (a series and its changed days).
final class DavObject {
  const DavObject({required this.uri, required this.etag, required this.text});

  final Uri uri;

  /// The version the server gave it: a write sends it back so that one changed meanwhile is
  /// refused, not overwritten.
  final String? etag;

  /// Its iCalendar text, as the server keeps it.
  final String text;
}

/// Where an account's calendars live, once found: its principal and calendar home.
final class DavAccountHome {
  const DavAccountHome({required this.principal, required this.home});

  final Uri principal, home;
}
