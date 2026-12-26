import 'dart:async';
import 'dart:math' as math;

import 'package:caldav/caldav.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../platform/device_zone.dart';
import 'caldav_accounts.dart';
import 'caldav_copy.dart';
import 'today.dart';

/// How far back and ahead of today a CalDAV calendar's events are read (the device's range).
const calDavBack = Duration(days: 183), calDavAhead = Duration(days: 548);

/// How often the calendars are asked whether they changed while the calendar is open.
const calDavEvery = Duration(minutes: 15);

/// Each CalDAV account's calendars and events (internal 1128), by the account's id: its copy
/// read first, then synced (on opening, every [calDavEvery], when asked): only the calendars
/// whose version (CTag) moved are read again. Changes are written back object by object,
/// guarded by their ETags ([CalDavSync.save], [CalDavSync.remove]).
final calDavProvider = NotifierProvider.autoDispose<CalDavSync, Map<String, CalDavAccountData>>(
  CalDavSync.new,
);

class CalDavSync extends Notifier<Map<String, CalDavAccountData>> {
  /// Each account's work, one after another: a write never meets a sync halfway.
  final _queues = <String, Future<void>>{};
  Timer? _timer;

  @override
  Map<String, CalDavAccountData> build() {
    final accounts = ref.watch(calDavAccountsProvider).value ?? const <CalDavAccount>[];
    _timer ??= Timer.periodic(calDavEvery, (_) {
      for (final id in state.keys) {
        unawaited(sync(id));
      }
    });
    ref.onDispose(() {
      _timer?.cancel();
      _timer = null;
    });
    final before = stateOrNull ?? const <String, CalDavAccountData>{};
    for (final a in accounts.where((a) => !before.containsKey(a.id))) {
      _queue(a.id, () => _open(a));
    }
    return {for (final a in accounts) a.id: before[a.id] ?? const CalDavAccountData(loading: true)};
  }

  CalDavAccount? _account(String id) =>
      ref.read(calDavAccountsProvider).value?.where((a) => a.id == id).firstOrNull;

  DateTime get _now => ref.read(clockProvider)();

  Future<CalDavStore?> get _store async {
    try {
      return await ref.read(calDavStoreProvider.future);
    } on Object {
      return null;
    }
  }

  Future<void> _queue(String id, Future<void> Function() work) {
    final done = (_queues[id] ?? Future.value()).then((_) => work());
    _queues[id] = done.then<void>((_) {}, onError: (Object _) {});
    return done;
  }

  void _set(String id, CalDavAccountData Function(CalDavAccountData) change) {
    if (!ref.mounted || !state.containsKey(id)) return;
    state = {...state, id: change(state[id]!)};
  }

  /// Its copy, then the server.
  Future<void> _open(CalDavAccount a) async {
    final copy = CalDavAccountData.fromJson(await (await _store)?.read(calDavCopyFile(a.id)) ?? '');
    if (copy != null) await _take(a.id, copy.calendars, copy.objects, synced: copy.synced, keep: false);
    await _sync(a.id);
  }

  /// Account [id] synced (after what is under way); [all]: every calendar read again.
  Future<void> sync(String id, {bool all = false}) => _queue(id, () => _sync(id, all: all));

  Future<void> _sync(String id, {bool all = false, Uri? only}) async {
    final a = _account(id);
    if (a == null) return;
    _set(id, (d) => d.copyWith(loading: true));
    try {
      await _withServer(a, (dav) async {
        final calendars = await dav.calendars(a.home);
        final before = state[id] ?? const CalDavAccountData();
        final today = dayOnly(_now), objects = <String, List<DavObject>>{};
        for (final c in calendars) {
          final had = before.calendars.where((b) => b.uri == c.uri).firstOrNull;
          final kept = before.objects['${c.uri}'];
          final same = had?.version != null && had!.version == c.version;
          objects['${c.uri}'] = !all && c.uri != only && same && kept != null
              ? kept
              : await dav.events(c.uri, today.subtract(calDavBack), today.add(calDavAhead));
        }
        await _take(id, calendars, objects, synced: _now);
      });
    } on Object catch (e) {
      _set(id, (d) => d.copyWith(error: _words(e), loading: false));
    }
  }

  /// [calendars] and their [objects] read into events (off the UI isolate), then kept.
  Future<void> _take(
    String id,
    List<DavCalendar> calendars,
    Map<String, List<DavObject>> objects, {
    DateTime? synced,
    bool keep = true,
  }) async {
    final items = <(String, String)>[], at = <(DavCalendar, String, DavObject)>[];
    for (final c in calendars) {
      final calendarId = calDavCalendarId(id, c.uri);
      for (final o in objects['${c.uri}'] ?? const <DavObject>[]) {
        items.add((o.text, calendarId));
        at.add((c, calendarId, o));
      }
    }
    final read = await ref.read(calDavReadProvider)(items);
    final events = <CalEvent>[], refs = <String, CalDavRef>{};
    for (final (i, (c, calendarId, o)) in at.indexed) {
      final found = calDavRefs(c, calendarId, o, read[i]);
      for (final e in read[i]) {
        // A UID twice in a calendar (a server that let it): the first object's.
        if (refs.containsKey(e.id) || !found.containsKey(e.id)) continue;
        refs[e.id] = found[e.id]!;
        events.add(e);
      }
    }
    final data = CalDavAccountData(
      calendars: calendars,
      objects: objects,
      events: events,
      refs: refs,
      synced: synced ?? state[id]?.synced,
    );
    _set(id, (_) => data);
    if (keep) await (await _store)?.write(calDavCopyFile(id), data.toJson());
  }

  Future<T> _withServer<T>(CalDavAccount a, Future<T> Function(CalDav dav) work) async {
    final password = await ref.read(calDavPasswordsProvider).read(a.id);
    if (password == null) {
      throw const DavFailure('The password isn’t on this device. Remove the account and add it again.');
    }
    final dav = ref.read(calDavConnectProvider)(a.user, password);
    try {
      return await work(dav);
    } finally {
      dav.close();
    }
  }

  // MARK: Writes

  /// [now] saved: a new event ([was] null) in its calendar, or [was] changed, as a whole or
  /// (a repeating one's) at [occurrence], alone or with the times after it ([following]).
  /// Then its calendar is read again. Throws [DavFailure] ([DavChanged]: the event changed
  /// on the server meanwhile; it is read again, the change not made).
  Future<void> save(CalEvent now, {CalEvent? was, DateTime? occurrence, bool following = false}) {
    final id = calDavAccountOf(now.calendar);
    return _queue(id, () async {
      final a = _account(id), data = state[id];
      if (a == null || data == null) throw const DavFailure('The account isn’t on this device.');
      final stamp = _now.toUtc();
      if (was == null) {
        final calendar = data.calendars.where((c) => calDavCalendarId(id, c.uri) == now.calendar).firstOrNull;
        if (calendar == null) throw const DavFailure('The calendar isn’t on the server any more.');
        final uid = newEventUid(), zone = await ref.read(deviceZoneProvider).name();
        final text = icsNewEvent(now, uid: uid, now: stamp, zone: zone);
        return _write(a, calendar.uri, (dav) => dav.put(CalDavClient.newObject(calendar.uri, uid), text));
      }
      final at = _ref(data, was);
      final uid = newEventUid();
      final out = icsChange(
        at.object.text,
        uid: at.uid,
        was: was,
        now: now,
        occurrence: at.changedDay ?? occurrence,
        following: following && at.changedDay == null,
        stamp: stamp,
        newUid: uid,
      );
      await _write(a, at.calendar.uri, (dav) async {
        await dav.put(at.object.uri, out.text!, etag: at.object.etag);
        if (out.added case final added?) await dav.put(CalDavClient.newObject(at.calendar.uri, uid), added);
      });
    });
  }

  /// [e] deleted: as a whole, or (a repeating one's) its time [occurrence], alone or with the
  /// ones after it ([following]).
  Future<void> remove(CalEvent e, {DateTime? occurrence, bool following = false}) {
    final id = calDavAccountOf(e.calendar);
    return _queue(id, () async {
      final a = _account(id), data = state[id];
      if (a == null || data == null) throw const DavFailure('The account isn’t on this device.');
      final at = _ref(data, e);
      final out = icsDelete(
        at.object.text,
        uid: at.uid,
        occurrence: at.changedDay ?? occurrence,
        following: following && at.changedDay == null,
        stamp: _now.toUtc(),
      );
      await _write(a, at.calendar.uri, (dav) async {
        if (out.text case final text?) {
          await dav.put(at.object.uri, text, etag: at.object.etag);
        } else {
          await dav.delete(at.object.uri, etag: at.object.etag);
        }
      });
    });
  }

  CalDavRef _ref(CalDavAccountData data, CalEvent e) =>
      data.refs[e.id] ??
      data.refs[e.series] ??
      (throw const DavFailure('The event isn’t on the server yet. Try again in a moment.'));

  /// [write] on [a]'s server, then [calendar] read again, whatever happened.
  Future<void> _write(CalDavAccount a, Uri calendar, Future<void> Function(CalDav dav) write) async {
    Object? failed;
    try {
      await _withServer(a, write);
    } on Object catch (e) {
      failed = e;
    }
    await _sync(a.id, only: calendar);
    if (failed != null) throw failed is DavFailure ? failed : DavFailure(_words(failed));
  }

  String _words(Object e) => switch (e) {
    DavFailure(status: 401) => 'The server refused the password. Remove the account and add it again.',
    DavFailure(:final message) => message,
    _ => 'The server couldn’t be reached.',
  };
}

/// A new event's UID: a random UUID (version 4), as Apple's apps write them.
String newEventUid() {
  final r = math.Random.secure();
  final b = [for (var i = 0; i < 16; i++) r.nextInt(256)];
  b[6] = (b[6] & 0x0F) | 0x40;
  b[8] = (b[8] & 0x3F) | 0x80;
  final hex = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join().toUpperCase();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-${hex.substring(20)}';
}
