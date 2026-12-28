import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';
import 'package:vault/vault.dart';

import '../platform/json_fields.dart';
import '../services/services.dart';
import 'event_notes.dart';

// To-do and Calendar's settings on this device (internal 901), in the device's preferences
// (internal 1263): the calendars and to-do lists hidden (per vault: they are its folders and
// headings), the holidays' countries and regions, the views last open, Show Done.

/// A country whose holidays show: its ISO 3166 code (the `holidays` table's), one of its
/// regions (its code in the table; null: the national holidays), its colour (a calendar
/// colour's name; null: one by its place in the list).
typedef HolidayPick = ({String country, String? region, String? color});

/// The countries whose holidays show, in their order (several since internal 1008); null:
/// none picked (the device's region's).
const holidayPicksPreference = Preference<List<HolidayPick>?>(
  'planner.holidays',
  _picks,
  encode: _savedPicks,
);

List<HolidayPick>? _picks(Object? saved) => saved is List
    ? [
        for (final p in saved)
          if (p case final Map<String, Object?> m)
            if (m.string('country') case final country?)
              (country: country, region: m.string('region'), color: m.string('color')),
      ]
    : null;

List<Object?>? _savedPicks(List<HolidayPick>? picks) => picks == null
    ? null
    : [
        for (final p in picks) {'country': p.country, 'region': ?p.region, 'color': ?p.color},
      ];

/// The calendar's view last open (its name); null: the calendar's first.
const calendarViewPreference = Preference<String?>('planner.calendarView', Saved.text);

/// The To-do screen's list last open (`upcoming`, or a list's title); null: Upcoming.
const todoViewPreference = Preference<String?>('planner.todoView', Saved.text);

/// Whether the to-dos done show (To-do's Show Done).
const showDonePreference = Preference<bool>('planner.showDone', Saved.flag);

/// Whether the Files list shows the calendar's folder (`Events/`) and the to-do lists' note
/// (`To-do.md`), hidden there by default (internal 1009); search and links find them anyway.
const showPlannerFilesPreference = Preference<bool>('planner.showFiles', Saved.flag);

// Notifications (internal 1289), this device's own: the same vault may ring on a phone and stay
// quiet on a Mac.

/// Whether events and to-dos notify on this device.
const notifyPreference = Preference<bool>('planner.notify', _onUnlessOff);

/// Whether the system was asked to let the app notify (once, the first time there is something to).
const notifyAskedPreference = Preference<bool>('planner.notifyAsked', Saved.flag);

/// Whether notifications were put off when the app was set up (Not Now): the system then asks at the
/// next event or to-do with a date, not for those there already.
const notifyLaterPreference = Preference<bool>('planner.notifyLater', Saved.flag);

/// When the day's own come (all-day events, to-dos with no time, the summary): minutes from
/// midnight, 9:00 until picked.
const notifyMorningPreference = Preference<int>('planner.notifyMorning', _morning);

/// Whether a quiet summary of the day comes every morning.
const notifySummaryPreference = Preference<bool>('planner.notifySummary', _onUnlessOff);

/// The reminder a new event with a time starts with, in minutes before it (10 until picked);
/// null: none.
const newEventReminderPreference = Preference<int?>(
  'planner.newEventReminder',
  _newReminder,
  encode: _savedReminder,
);

/// Per vault id: how each calendar's events notify, by its id (`Events/Work`, `todo:Inbox`,
/// `holidays:IT`, a subscription's, an account's); one not there does as its kind does.
const calendarAlertsPreference = Preference<Map<String, Map<String, Urgency>>>(
  'planner.calendarAlerts',
  _alerts,
  encode: _savedAlerts,
);

bool _onUnlessOff(Object? saved) => saved != false;

int _morning(Object? saved) => switch (Saved.number(saved)) {
  final m? when m >= 0 && m < Duration.minutesPerDay => m,
  _ => 9 * 60,
};

int? _newReminder(Object? saved) => switch (Saved.number(saved)) {
  null => 10,
  final m => m < 0 ? null : m,
};

int _savedReminder(int? minutes) => minutes ?? -1;

Map<String, Map<String, Urgency>> _alerts(Object? saved) => {
  for (final MapEntry(:key, :value) in (Saved.map(saved) ?? const {}).entries)
    key: {
      for (final MapEntry(key: id, value: level) in (Saved.map(value) ?? const {}).entries)
        id: ?Urgency.named(Saved.text(level)),
    },
};

Map<String, Object?>? _savedAlerts(Map<String, Map<String, Urgency>> all) {
  final kept = {
    for (final MapEntry(:key, :value) in all.entries)
      if (value.isNotEmpty) key: {for (final MapEntry(key: id, value: u) in value.entries) id: u.name},
  };
  return kept.isEmpty ? null : kept;
}

/// Per vault id: the calendars hidden (calendar folder paths).
const hiddenCalendarsPreference = Preference<Map<String, Set<String>>>(
  'planner.hiddenCalendars',
  _byVault,
  encode: _savedByVault,
);

/// Per vault id: the to-do lists hidden from the calendar (their titles).
const hiddenTodoListsPreference = Preference<Map<String, Set<String>>>(
  'planner.hiddenTodoLists',
  _byVault,
  encode: _savedByVault,
);

Map<String, Set<String>> _byVault(Object? saved) => saved is Map<String, Object?>
    ? {for (final MapEntry(:key, :value) in saved.entries) key: Saved.textSet(value)}
    : const {};

Map<String, Object?> _savedByVault(Map<String, Set<String>> all) => {
  for (final MapEntry(:key, :value) in all.entries)
    if (value.isNotEmpty) key: Saved.sorted(value),
};

String? _vaultId(Ref ref) => ref.watch(openVaultProvider.select((s) => s.value?.record.id));

/// The open vault's calendars hidden on this device (calendar ids).
final hiddenCalendarsProvider = Provider.autoDispose<Set<String>>((ref) {
  final id = _vaultId(ref);
  return id == null ? const {} : ref.watch(hiddenCalendarsPreference.provider)[id] ?? const {};
});

/// The open vault's to-do lists hidden from the calendar on this device (their titles).
final hiddenTodoListsProvider = Provider.autoDispose<Set<String>>((ref) {
  final id = _vaultId(ref);
  return id == null ? const {} : ref.watch(hiddenTodoListsPreference.provider)[id] ?? const {};
});

/// How the open vault's calendars notify, as picked on this device ([calendarAlertsPreference]).
final calendarAlertsProvider = Provider.autoDispose<Map<String, Urgency>>((ref) {
  final id = _vaultId(ref);
  return id == null ? const {} : ref.watch(calendarAlertsPreference.provider)[id] ?? const {};
});

/// The open vault's calendars, by name: its calendar folders (an empty one too) and any an
/// event is in, each with its folder's colour (null: the default, blue).
final calendarsProvider = Provider.autoDispose<List<EventCalendar>>((ref) {
  final notes = ref.watch(eventNotesProvider).value ?? EventNotes.empty;
  final looks = ref.watch(folderLooksProvider).value ?? const {};
  final ids = {...notes.folders, for (final e in notes.events.values) e.calendar}.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return [for (final id in ids) EventCalendar(id: id, color: looks[VaultPath(id)]?.color)];
});

/// The settings' changes, each saved at once.
final plannerSettingsProvider = Provider.autoDispose<PlannerSettings>(
  (ref) => PlannerSettings(ref.read(devicePreferencesProvider.notifier), vaultId: _vaultId(ref)),
);

final class PlannerSettings {
  PlannerSettings(this._preferences, {required this.vaultId});

  final DevicePreferencesNotifier _preferences;

  /// The open vault (null: none; the hidden ones aren't kept then).
  final String? vaultId;

  Future<void> setHiddenCalendars(Set<String> ids) => _hide(hiddenCalendarsPreference, ids);

  Future<void> setHiddenTodoLists(Set<String> titles) => _hide(hiddenTodoListsPreference, titles);

  Future<void> _hide(Preference<Map<String, Set<String>>> hidden, Set<String> ids) async {
    if (vaultId case final id?) {
      await _preferences.change((p) => p.withValue(hidden, {...p.get(hidden), id: ids}));
    }
  }

  /// How calendar [id]'s events notify (null: as its kind does).
  Future<void> setCalendarAlerts(String id, Urgency? level) => _changeAlerts((alerts) {
    level == null ? alerts.remove(id) : alerts[id] = level;
  });

  /// Calendar [from] is [to] now (renamed; null: deleted): what it had picked goes with it.
  Future<void> renameCalendarAlerts(String from, String? to) => _changeAlerts((alerts) {
    final level = alerts.remove(from);
    if (level != null && to != null) alerts[to] = level;
  });

  Future<void> _changeAlerts(void Function(Map<String, Urgency> alerts) change) async {
    final id = vaultId;
    if (id == null) return;
    await _preferences.change((p) {
      final all = p.get(calendarAlertsPreference), alerts = {...?all[id]};
      change(alerts);
      return p.withValue(calendarAlertsPreference, {...all, id: alerts});
    });
  }

  /// The countries whose holidays show, in their order (null: the device's region's).
  Future<void> setHolidays(List<HolidayPick>? picks) => _preferences.set(holidayPicksPreference, picks);

  Future<void> setShowDone(bool show) => _preferences.set(showDonePreference, show);

  Future<void> setCalendarView(String view) => _preferences.set(calendarViewPreference, view);

  Future<void> setTodoView(String view) => _preferences.set(todoViewPreference, view);
}
