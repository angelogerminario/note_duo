import 'dart:async';

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../design/device_clock.dart';
import '../platform/notifications.dart';
import '../services/services.dart';
import 'alert_taps.dart';
import 'caldav_events.dart';
import 'device_events.dart';
import 'event_notes.dart';
import 'feeds.dart';
import 'holidays_data.dart';
import 'planner_settings.dart';
import 'today.dart';
import 'todo_edits.dart';

// The notifications of the open vault's events and to-dos (internal 1289–1290): planned by
// `package:planner`, handed to the system ahead, so they come with the app closed. Planned again
// whenever something they say changes; what was handed over stays while no vault is open.

/// What the notifications are planned from.
typedef AlertSources = ({
  String vault,
  bool on,
  List<AlertCalendar> calendars,
  List<AlertList> lists,
  AlertOptions options,
});

/// [AlertSources] as they are now; null while no vault is open or its data is still being read.
final alertSourcesProvider = Provider.autoDispose<AlertSources?>((ref) {
  if (!ref.watch(devicePreferencesProvider.select((p) => p.hasValue))) return null;
  final vault = ref.watch(openVaultIdProvider);
  if (vault == null) return null;
  if (!ref.watch(notifyPreference.provider)) {
    return (vault: vault, on: false, calendars: const [], lists: const [], options: const AlertOptions());
  }
  final notes = ref.watch(eventNotesProvider), todos = ref.watch(todoFileProvider);
  final holidays = ref.watch(holidaysProvider);
  if (!notes.hasValue || notes.isLoading || todos == null || (holidays.isLoading && !holidays.hasValue)) {
    return null;
  }
  final levels = ref.watch(calendarAlertsProvider), hidden = ref.watch(hiddenCalendarsProvider);
  final today = ref.watch(todayProvider);

  Iterable<AlertCalendar> calendars(Iterable<CalEvent> events, {Urgency? usual, bool keepsReminders = true}) {
    final by = <String, List<CalEvent>>{};
    for (final e in events) {
      if (!hidden.contains(e.calendar)) (by[e.calendar] ??= []).add(e);
    }
    return [
      for (final MapEntry(key: id, value: events) in by.entries)
        AlertCalendar(events, level: levels[id], usual: usual, keepsReminders: keepsReminders),
    ];
  }

  // The device's own calendars notify in their own app: read only once one is asked for here.
  final device = levels.entries.any((l) => isDeviceId(l.key) && l.value != Urgency.off)
      ? ref.watch(deviceEventsProvider).events
      : const <CalEvent>[];
  return (
    vault: vault,
    on: true,
    calendars: [
      ...calendars(notes.requireValue.events.values),
      for (final account in ref.watch(calDavProvider).values) ...calendars(account.events),
      for (final feed in ref.watch(feedsProvider).values)
        ...calendars(feed.events, usual: Urgency.quiet, keepsReminders: false),
      for (final h in holidays.value ?? const <HolidayCalendar>[])
        ...calendars([
          for (final day in h.holidays.between(today, addDays(today, alertDays + 1))) holidayEvent(h.id, day),
        ], usual: Urgency.quiet),
      ...calendars(device, usual: Urgency.off),
    ],
    lists: [
      for (final l in todos.lists) (title: l.title, todos: l.items, level: levels[todoListAlertId(l.title)]),
    ],
    options: AlertOptions(
      morning: ref.watch(notifyMorningPreference.provider),
      reminder: ref.watch(newEventReminderPreference.provider),
      summary: ref.watch(notifySummaryPreference.provider),
      hideTitles: ref.watch(vaultLockProvider.select((l) => l.settings.isEnabled)),
      clock: deviceClock,
    ),
  );
});

/// The notifications on this device.
@immutable
final class AlertsNow {
  const AlertsNow({this.available = false, this.allowed, this.plan = const []});

  /// Whether this system can hold them.
  final bool available;

  /// Whether the user lets the app notify; null: not known yet.
  final bool? allowed;

  /// Those to come, the nearest first.
  final List<PlannedAlert> plan;

  AlertsNow copyWith({bool? allowed, List<PlannedAlert>? plan}) =>
      AlertsNow(available: available, allowed: allowed ?? this.allowed, plan: plan ?? this.plan);
}

/// Plans the notifications and keeps the system's the same, while it is listened to (the open
/// vault's screens do).
final alertsProvider = NotifierProvider<Alerts, AlertsNow>(Alerts.new);

/// How long changes gather before they are planned (typing in To-do.md, a sync).
final alertGatherProvider = Provider<Duration>((ref) => const Duration(seconds: 2));

class Alerts extends Notifier<AlertsNow> {
  Timer? _later;

  /// What the system was last handed, and for which vault; null: nothing yet.
  ({String vault, List<PlannedAlert> plan})? _handed;

  /// What the vault had of its own when it was first planned, with the question put off.
  ({String vault, Set<String> own})? _before;

  Notifications get _system => ref.read(notificationsProvider);

  @override
  AlertsNow build() {
    final system = ref.watch(notificationsProvider);
    _handed = null;
    if (!system.available) return const AlertsNow();
    final taps = system.taps.listen((payload) {
      if (AlertTap.parse(payload) case final tap?) ref.read(alertTapProvider.notifier).tapped(tap);
    });
    final life = AppLifecycleListener(
      onResume: () => unawaited(_resumed()),
      // What was just written is handed over before the app sleeps.
      onHide: () {
        if (_later != null) _plan();
      },
    );
    ref
      ..listen(alertSourcesProvider, (_, _) => _soon())
      ..onDispose(() {
        _later?.cancel();
        _later = null;
        life.dispose();
        unawaited(taps.cancel());
      });
    _soon();
    unawaited(_check());
    return const AlertsNow(available: true);
  }

  void _soon() {
    _later?.cancel();
    _later = Timer(ref.read(alertGatherProvider), _plan);
  }

  /// Whether the app may notify, as the system says now.
  Future<bool> _check() async {
    final allowed = await _system.allowed();
    if (ref.mounted && allowed != state.allowed) state = state.copyWith(allowed: allowed);
    return allowed;
  }

  /// Back on the screen: the time has moved on (or its zone), or it was allowed in Settings.
  Future<void> _resumed() async {
    final before = state.allowed, now = await _check();
    if (!ref.mounted) return;
    if (now && before != true) _handed = null;
    _plan();
  }

  void _plan() {
    _later?.cancel();
    _later = null;
    final from = ref.read(alertSourcesProvider);
    if (from == null) return;
    final plan = !from.on
        ? const <PlannedAlert>[]
        : planAlerts(
            now: ref.read(clockProvider)(),
            calendars: from.calendars,
            lists: from.lists,
            options: from.options,
          );
    if (_handed case final last? when last.vault == from.vault && listEquals(last.plan, plan)) return;
    _handed = (vault: from.vault, plan: plan);
    state = state.copyWith(plan: plan);
    unawaited(_hand(from, plan));
  }

  Future<void> _hand(AlertSources from, List<PlannedAlert> plan) async {
    final preferences = ref.read(devicePreferencesProvider.notifier);
    // Asked for once, when the vault has something of its own to say (not for holidays alone).
    if (!ref.read(notifyAskedPreference.provider) && _mayAsk(from, plan)) {
      await preferences.set(notifyAskedPreference, true);
      await ask();
    }
    // Planned again meanwhile (the question waits for its answer): the later plan is the one.
    if (!ref.mounted || !identical(_handed?.plan, plan)) return;
    final hide = from.options.hideTitles;
    await _system.schedule([
      for (final a in plan)
        Notice(
          id: alertNumber(a.key),
          at: a.at,
          level: switch (a.urgency) {
            Urgency.urgent => NoticeLevel.urgent,
            Urgency.normal => NoticeLevel.normal,
            Urgency.quiet || Urgency.off => NoticeLevel.quiet,
          },
          title: a.title,
          body: a.body,
          payload: AlertTap.payload(from.vault, a, hideNames: hide),
        ),
    ]);
  }

  /// Whether there is something to ask for; put off ([notifyLaterPreference]), something new.
  bool _mayAsk(AlertSources from, List<PlannedAlert> plan) {
    final own = _own(from, plan);
    if (!ref.read(notifyLaterPreference.provider)) return own.isNotEmpty;
    if (_before?.vault != from.vault) _before = (vault: from.vault, own: own);
    return !_before!.own.containsAll(own);
  }

  /// The vault's own events and to-dos with a date, by their ids.
  static Set<String> _own(AlertSources from, List<PlannedAlert> plan) => {
    for (final a in plan)
      if (a.kind != AlertKind.day) a.id,
    for (final l in from.lists)
      for (final t in l.todos)
        if (!t.done && t.due != null) t.title,
  };

  /// Lets the app notify, from a button: the system's question the first time, its settings after that
  /// (it asks only once).
  Future<void> allow() async {
    if (ref.read(notifyAskedPreference.provider)) return openSettings();
    await ref.read(devicePreferencesProvider.notifier).set(notifyAskedPreference, true);
    await ask();
    if (!ref.mounted || state.allowed != true) return;
    // What was handed over before the yes may have been dropped.
    _handed = null;
    _plan();
  }

  /// The system's question, when it wasn't answered yet; then whether the app may notify.
  Future<void> ask() async {
    final allowed = await _system.ask();
    if (ref.mounted) state = state.copyWith(allowed: allowed);
  }

  Future<void> openSettings() => _system.openSettings();
}

/// A to-do list's id among the calendars ([calendarAlertsPreference], the calendar's own).
String todoListAlertId(String title) => 'todo:$title';

/// [key] as a number the same on every run (FNV-1a, 31 bits: Android's ids are ints).
int alertNumber(String key) {
  var hash = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}
