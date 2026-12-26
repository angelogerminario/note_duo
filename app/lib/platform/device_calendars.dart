import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'json_fields.dart';

// The device's calendars (internal 1111–1114): the accounts set up in the system's settings
// (iCloud, Google, Exchange, on the device) through EventKit on the iPhone, the iPad and the
// Mac (ios/Runner/DeviceCalendars.swift, the same file in macos/Runner). Android has none yet
// (`device_calendar_plus` could give them); Windows and Linux have none.

/// Whether the app may read the device's calendars.
enum CalendarAccess {
  granted,

  /// Never asked: the system asks once, when the user taps to see them.
  notAsked,
  denied,

  /// Not the user's to give (a managed device, Screen Time).
  restricted,

  /// Only adding events was allowed (another app's kind of question): read access is asked in
  /// Settings.
  writeOnly,

  /// This system has no calendars the app can reach.
  unavailable,
}

/// A calendar of the device: its account's name (`iCloud`, an address) and id, the kind of
/// account (`local`, `caldav`, `exchange`, `icloud`, `subscribed`, `birthdays`, `other`).
typedef DeviceCalendar = ({
  String id,
  String name,
  String color,
  String account,
  String accountId,
  String accountKind,
  bool writable,
});

/// A time of an event of the device's calendars (a repeating one's each time): `id` is the
/// event's (the same for each time of a series), `occurrence` the time it had in its series;
/// `repeat` the series' rule as the editor's (`Repeat`'s name: `weekly`, `custom`), `until` its
/// last time, `reminder` minutes before.
typedef DeviceEvent = ({
  String id,
  String calendar,
  DateTime occurrence,
  DateTime start,
  DateTime end,
  bool allDay,
  String title,
  String? location,
  String? notes,
  String? url,
  int? reminder,
  String? repeat,
  DateTime? until,
  bool detached,
});

/// What a save sends: a new event (no `id`) in `calendar`, or an event's change: its time at
/// `occurrence` alone, or with the ones after it (`following`). `reminder` is sent when it
/// changed (`changeReminder`); `repeat` (`Repeat`'s name) makes an event repeat, until `until`.
typedef DeviceEventEdit = ({
  String calendar,
  String? id,
  DateTime? occurrence,
  bool following,
  String title,
  DateTime start,
  DateTime end,
  bool allDay,
  String? location,
  String? notes,
  String? url,
  bool changeReminder,
  int? reminder,
  String? repeat,
  DateTime? until,
});

/// Why a change to the device's calendars failed, in words.
final class DeviceCalendarFailure implements Exception {
  const DeviceCalendarFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class DeviceCalendars {
  /// Whether this system has calendars the app can reach.
  bool get available;

  Future<CalendarAccess> access();

  /// The system's question (once); then what was answered.
  Future<CalendarAccess> requestAccess();

  /// Where access is given back: the app's page in Settings, Privacy › Calendars on a Mac.
  Future<void> openSettings();

  Future<List<DeviceCalendar>> calendars();

  /// The times of events between [from] and [to] (four years at most), cancelled ones left
  /// out.
  Future<List<DeviceEvent>> events(DateTime from, DateTime to);

  /// An event each time the calendars change (another app, an account's sync).
  Stream<void> get changes;

  /// Saves [e]; its id. Throws [DeviceCalendarFailure].
  Future<String?> save(DeviceEventEdit e);

  /// Deletes event [id]'s time at [occurrence], or it and the ones after it ([following]).
  /// Throws [DeviceCalendarFailure].
  Future<void> remove(String id, DateTime occurrence, {required bool following});
}

final deviceCalendarsProvider = Provider<DeviceCalendars>((ref) {
  final host = switch (defaultTargetPlatform) {
    TargetPlatform.iOS || TargetPlatform.macOS when !kIsWeb => EventKitCalendars(),
    _ => const NoDeviceCalendars(),
  };
  if (host is EventKitCalendars) ref.onDispose(host.dispose);
  return host;
});

/// EventKit over the `noteduo/calendars` channel.
final class EventKitCalendars implements DeviceCalendars {
  EventKitCalendars() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') _changes.add(null);
    });
  }

  static const _channel = MethodChannel('noteduo/calendars');
  final _changes = StreamController<void>.broadcast();

  void dispose() {
    _channel.setMethodCallHandler(null);
    unawaited(_changes.close());
  }

  @override
  bool get available => true;

  @override
  Stream<void> get changes => _changes.stream;

  static CalendarAccess _access(String? name) =>
      CalendarAccess.values.asNameMap()[name] ?? CalendarAccess.denied;

  @override
  Future<CalendarAccess> access() async {
    try {
      return _access(await _channel.invokeMethod<String>('access'));
    } on MissingPluginException {
      return CalendarAccess.unavailable;
    }
  }

  @override
  Future<CalendarAccess> requestAccess() async {
    try {
      return _access(await _channel.invokeMethod<String>('requestAccess'));
    } on MissingPluginException {
      return CalendarAccess.unavailable;
    }
  }

  @override
  Future<void> openSettings() => _channel.invokeMethod<void>('openSettings');

  @override
  Future<List<DeviceCalendar>> calendars() async {
    final list = await _channel.invokeListMethod<Map<Object?, Object?>>('calendars') ?? const [];
    return [for (final m in list) ?calendarOf(m)];
  }

  @override
  Future<List<DeviceEvent>> events(DateTime from, DateTime to) async {
    final list =
        await _channel.invokeListMethod<Map<Object?, Object?>>('events', {
          'from': from.millisecondsSinceEpoch,
          'to': to.millisecondsSinceEpoch,
        }) ??
        const [];
    return [for (final m in list) ?eventOf(m)];
  }

  @override
  Future<String?> save(DeviceEventEdit e) => _write('save', {
    'calendar': e.calendar,
    'id': ?e.id,
    'occurrence': ?e.occurrence?.millisecondsSinceEpoch,
    'following': e.following,
    'title': e.title,
    'start': e.start.millisecondsSinceEpoch,
    'end': e.end.millisecondsSinceEpoch,
    'allDay': e.allDay,
    'location': ?e.location,
    'notes': ?e.notes,
    'url': ?e.url,
    if (e.changeReminder) 'reminder': e.reminder,
    'repeat': ?e.repeat,
    'until': ?e.until?.millisecondsSinceEpoch,
  });

  @override
  Future<void> remove(String id, DateTime occurrence, {required bool following}) =>
      _write('remove', {'id': id, 'occurrence': occurrence.millisecondsSinceEpoch, 'following': following});

  Future<String?> _write(String method, Map<String, Object?> args) async {
    try {
      return await _channel.invokeMethod<String>(method, args);
    } on PlatformException catch (e) {
      throw DeviceCalendarFailure(e.message ?? 'Couldn’t save the change.');
    } on MissingPluginException {
      throw const DeviceCalendarFailure('This device has no calendars Note Duo can change.');
    }
  }

  /// A calendar as the channel sends it; null when it isn't one.
  @visibleForTesting
  static DeviceCalendar? calendarOf(Map<Object?, Object?> m) {
    final id = m['id'], name = m['name'];
    if (id is! String || id.isEmpty || name is! String) return null;
    String text(String key) => m.string(key) ?? '';
    return (
      id: id,
      name: name,
      color: text('color'),
      account: text('account'),
      accountId: text('accountId'),
      accountKind: text('accountKind'),
      writable: m['writable'] == true,
    );
  }

  /// An event's time as the channel sends it; null when it isn't one.
  @visibleForTesting
  static DeviceEvent? eventOf(Map<Object?, Object?> m) {
    final id = m['id'], calendar = m['calendar'], start = m['start'], end = m['end'];
    if (id is! String || id.isEmpty || calendar is! String || start is! int || end is! int) return null;
    DateTime at(Object? ms) => DateTime.fromMillisecondsSinceEpoch(ms is int ? ms : start);
    String? text(String key) => switch (m.string(key)) {
      final s? when s.isNotEmpty => s,
      _ => null,
    };
    return (
      id: id,
      calendar: calendar,
      occurrence: at(m['occurrence']),
      start: at(start),
      end: at(end),
      allDay: m['allDay'] == true,
      title: text('title') ?? '',
      location: text('location'),
      notes: text('notes'),
      url: text('url'),
      reminder: m.integer('reminder'),
      repeat: text('repeat'),
      until: m['until'] is int ? at(m['until']) : null,
      detached: m['detached'] == true,
    );
  }
}

final class NoDeviceCalendars implements DeviceCalendars {
  const NoDeviceCalendars();

  @override
  bool get available => false;

  @override
  Future<CalendarAccess> access() async => CalendarAccess.unavailable;

  @override
  Future<CalendarAccess> requestAccess() async => CalendarAccess.unavailable;

  @override
  Future<void> openSettings() async {}

  @override
  Future<List<DeviceCalendar>> calendars() async => const [];

  @override
  Future<List<DeviceEvent>> events(DateTime from, DateTime to) async => const [];

  @override
  Stream<void> get changes => const Stream.empty();

  @override
  Future<String?> save(DeviceEventEdit e) => throw const DeviceCalendarFailure('No device calendars here.');

  @override
  Future<void> remove(String id, DateTime occurrence, {required bool following}) =>
      throw const DeviceCalendarFailure('No device calendars here.');
}
