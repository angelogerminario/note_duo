import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../platform/device_calendars.dart';
import '../services/settled_changes.dart';
import 'today.dart';

export '../platform/device_calendars.dart'
    show CalendarAccess, DeviceCalendar, DeviceCalendarFailure, DeviceEvent, DeviceEventEdit;

/// The device's calendars as the calendar shows them (internal 1111–1114): whether the app may
/// read them, the calendars, and their events' times as the planner's events, from half a year
/// back to a year and a half ahead. Never written to the vault (internal 1021).
@immutable
final class DeviceData {
  const DeviceData({
    this.access = CalendarAccess.unavailable,
    this.calendars = const [],
    this.events = const [],
    this.times = const {},
    this.loading = false,
  });

  final CalendarAccess access;
  final List<DeviceCalendar> calendars;
  final List<CalEvent> events;

  /// Each of [events]' time on the device, by the event's id: its event, series and place in it.
  final Map<String, DeviceEvent> times;
  final bool loading;
}

/// A device calendar's id in the calendar (`device:<EventKit's id>`): what a device keeps
/// hidden. Ids are the device's own: another device has others.
String deviceCalendarId(String id) => 'device:$id';
bool isDeviceId(String id) => id.startsWith('device:');

/// The device's own id of a [deviceCalendarId].
String deviceRawId(String id) => id.substring(7);

/// How far back and ahead of today the device's events are read.
const deviceBack = Duration(days: 183), deviceAhead = Duration(days: 548);

/// The device's calendars and events, read again when they change (another app, an account's
/// sync) and when the day moves on.
final deviceEventsProvider = NotifierProvider.autoDispose<DeviceEvents, DeviceData>(DeviceEvents.new);

class DeviceEvents extends Notifier<DeviceData> {
  int _reads = 0;

  DeviceCalendars get _host => ref.read(deviceCalendarsProvider);

  @override
  DeviceData build() {
    final host = ref.watch(deviceCalendarsProvider);
    ref.watch(todayProvider);
    if (!host.available) return const DeviceData();
    // A sync changes many events at once: one read after them.
    onSettledChanges(ref, host.changes, () => unawaited(_read()));
    unawaited(_read());
    return DeviceData(
      access: stateOrNull?.access ?? CalendarAccess.notAsked,
      calendars: stateOrNull?.calendars ?? const [],
      events: stateOrNull?.events ?? const [],
      times: stateOrNull?.times ?? const {},
      loading: true,
    );
  }

  Future<void> _read() async {
    final read = ++_reads, host = _host;
    final access = await host.access();
    if (!ref.mounted || read != _reads) return;
    if (access != CalendarAccess.granted) {
      state = DeviceData(access: access);
      return;
    }
    final today = dayOnly(ref.read(clockProvider)());
    try {
      final (calendars, times) = await (
        host.calendars(),
        host.events(today.subtract(deviceBack), today.add(deviceAhead)),
      ).wait;
      if (!ref.mounted || read != _reads) return;
      final ids = {for (final c in calendars) c.id};
      final byId = {
        for (final t in times)
          if (ids.contains(t.calendar)) deviceEventOf(t).id: t,
      };
      state = DeviceData(
        access: access,
        calendars: calendars,
        events: [for (final t in byId.values) deviceEventOf(t)],
        times: byId,
      );
    } on Object {
      if (ref.mounted && read == _reads) state = DeviceData(access: access, calendars: state.calendars);
    }
  }

  /// The system's question, then the calendars when it was yes.
  Future<CalendarAccess> requestAccess() async {
    final access = await _host.requestAccess();
    await _read();
    return access;
  }

  Future<void> openSettings() => _host.openSettings();

  /// Saves [e] on the device, then reads the calendars again (a change it didn't take goes
  /// back). Throws [DeviceCalendarFailure].
  Future<void> save(DeviceEventEdit e) async {
    try {
      await _host.save(e);
    } finally {
      await _read();
    }
  }

  /// Deletes event [id]'s time at [occurrence] (or with the ones after it), then reads again.
  Future<void> remove(String id, DateTime occurrence, {required bool following}) async {
    try {
      await _host.remove(id, occurrence, following: following);
    } finally {
      await _read();
    }
  }
}

/// A time of a device's event as the planner's event: one time, never a series (the device
/// gives each time of a repeating event on its own); an all-day one from its first day to its
/// last (the device's end is that day's last second, or the next midnight).
CalEvent deviceEventOf(DeviceEvent e) {
  final start = e.allDay ? dayOnly(e.start) : e.start;
  final DateTime end;
  if (e.allDay) {
    final last = dayOnly(e.end.subtract(const Duration(seconds: 1)));
    end = last.isBefore(start) ? start : last;
  } else {
    end = e.end.isBefore(start) ? start : e.end;
  }
  return CalEvent(
    id: 'device:${e.id}@${e.occurrence.millisecondsSinceEpoch}',
    calendar: deviceCalendarId(e.calendar),
    title: e.title.trim().isEmpty ? 'Untitled' : e.title,
    start: start,
    end: end,
    allDay: e.allDay,
    location: e.location,
    link: e.url,
    notes: e.notes,
    reminder: e.reminder,
  );
}

/// The device's calendars by account, in the order the device lists them.
List<({String id, String name, String kind, List<DeviceCalendar> calendars})> deviceAccounts(
  List<DeviceCalendar> calendars,
) {
  final byId = <String, List<DeviceCalendar>>{};
  for (final c in calendars) {
    (byId[c.accountId] ??= []).add(c);
  }
  return [
    for (final MapEntry(key: id, value: list) in byId.entries)
      (
        id: id,
        name: list.first.account.isEmpty ? 'Other' : list.first.account,
        kind: list.first.accountKind,
        calendars: list..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
      ),
  ];
}
