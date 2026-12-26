import 'dart:convert';
import 'dart:isolate';

import 'package:caldav/caldav.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../platform/json_fields.dart';

/// An event of a CalDAV calendar's: its calendar, the object (file) it is in, its UID there,
/// and, for a changed day of a series, that day.
typedef CalDavRef = ({DavCalendar calendar, DavObject object, String uid, DateTime? changedDay});

/// A CalDAV account's calendars on this device (internal 1128): as the server last gave them,
/// their events read, each event's place on the server, when they were synced, what went
/// wrong the last time.
@immutable
final class CalDavAccountData {
  const CalDavAccountData({
    this.calendars = const [],
    this.objects = const {},
    this.events = const [],
    this.refs = const {},
    this.synced,
    this.error,
    this.loading = false,
  });

  final List<DavCalendar> calendars;

  /// Each calendar's objects (from half a year back to a year and a half ahead) by its address.
  final Map<String, List<DavObject>> objects;
  final List<CalEvent> events;

  /// Where each of [events] is on the server, by the event's id.
  final Map<String, CalDavRef> refs;
  final DateTime? synced;

  /// The last sync's failure, in words; null when it worked.
  final String? error;
  final bool loading;

  CalDavAccountData copyWith({Object? error = _keep, bool? loading}) => CalDavAccountData(
    calendars: calendars,
    objects: objects,
    events: events,
    refs: refs,
    synced: synced,
    error: identical(error, _keep) ? this.error : error as String?,
    loading: loading ?? this.loading,
  );

  /// As kept on this device between launches: the calendars and their objects.
  String toJson() => jsonEncode({
    'synced': ?synced?.toUtc().toIso8601String(),
    'calendars': [
      for (final c in calendars)
        {
          'uri': '${c.uri}',
          'name': c.name,
          'color': ?c.color,
          'ctag': ?c.ctag,
          'syncToken': ?c.syncToken,
          'writable': c.writable,
          'order': ?c.order,
          'objects': [
            for (final o in objects['${c.uri}'] ?? const <DavObject>[])
              {'uri': '${o.uri}', 'etag': ?o.etag, 'text': o.text},
          ],
        },
    ],
  });

  /// [text]'s calendars and objects (their events not read yet); null when it can't be read.
  static ({List<DavCalendar> calendars, Map<String, List<DavObject>> objects, DateTime? synced})? fromJson(
    String text,
  ) {
    try {
      final json = jsonDecode(text) as Map<String, Object?>;
      final calendars = <DavCalendar>[], objects = <String, List<DavObject>>{};
      for (final c in (json['calendars'] as List).cast<Map<String, Object?>>()) {
        final uri = Uri.parse(c['uri']! as String);
        calendars.add(
          DavCalendar(
            uri: uri,
            name: c['name']! as String,
            color: c.integer('color'),
            ctag: c.string('ctag'),
            syncToken: c.string('syncToken'),
            writable: c['writable'] != false,
            order: c.integer('order'),
          ),
        );
        objects['$uri'] = [
          for (final o in (c['objects'] as List).cast<Map<String, Object?>>())
            DavObject(
              uri: Uri.parse(o['uri']! as String),
              etag: o.string('etag'),
              text: o['text']! as String,
            ),
        ];
      }
      return (calendars: calendars, objects: objects, synced: json.date('synced')?.toLocal());
    } on Object {
      return null;
    }
  }
}

const _keep = Object();

/// A CalDAV calendar's id in the calendar (`caldav:<account>:<its path>`): what a device keeps
/// hidden.
String calDavCalendarId(String account, Uri calendar) => 'caldav:$account:${calendar.path}';
bool isCalDavId(String id) => id.startsWith('caldav:');

/// The account of CalDAV calendar [id].
String calDavAccountOf(String id) => id.substring(7, id.indexOf(':', 7));

/// Reads objects' texts, each as its calendar's (tests read them in their own isolate).
typedef CalDavRead = Future<List<List<CalEvent>>> Function(List<(String text, String calendar)> items);

final calDavReadProvider = Provider<CalDavRead>((ref) => _readInIsolate);

/// Top level: the closure takes only the texts and ids to the isolate.
Future<List<List<CalEvent>>> _readInIsolate(List<(String, String)> items) =>
    Isolate.run(() => readCalDavObjects(items));

/// Each object's events; one that can't be read has none.
List<List<CalEvent>> readCalDavObjects(List<(String, String)> items) => [
  for (final (text, calendar) in items) _readOne(text, calendar),
];

List<CalEvent> _readOne(String text, String calendar) {
  try {
    return readIcs(text, calendar: calendar).events;
  } on Object {
    return const [];
  }
}

final _changedDay = RegExp(r'^(.*)@(\d{4})-(\d{2})-(\d{2})$');

/// Calendar [calendar]'s object [object] with its events [read] (`readIcs`' ids:
/// `<calendar id>/<UID>`, a changed day's `…@2026-12-02`): each event's [CalDavRef], by its id.
Map<String, CalDavRef> calDavRefs(
  DavCalendar calendar,
  String calendarId,
  DavObject object,
  List<CalEvent> read,
) {
  final out = <String, CalDavRef>{};
  for (final e in read) {
    if (!e.id.startsWith('$calendarId/')) continue;
    final rest = e.id.substring(calendarId.length + 1);
    final m = _changedDay.firstMatch(rest);
    // A UID can end in a date of its own: a changed day's names a series, or its UID isn't one.
    final changed = m != null && (e.series != null || !object.text.contains('UID:$rest'));
    out[e.id] = (
      calendar: calendar,
      object: object,
      uid: changed ? m[1]! : rest,
      changedDay: changed ? DateTime(int.parse(m[2]!), int.parse(m[3]!), int.parse(m[4]!)) : null,
    );
  }
  return out;
}
