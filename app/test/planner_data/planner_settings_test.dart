// To-do and Calendar's settings on this device (internal 901): hidden calendars and lists per
// vault, the holidays of the device's region unless one is picked (or none), the screen and
// views last open, Show Done; the holiday table decoded off the UI isolate; today moving on at
// midnight.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:note_duo/services/services.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('hidden calendars and lists are kept per vault, in the device preferences', () async {
    final preferences = MemoryPreferencesStore();
    final (c, _) = await plannerVault({}, preferences: preferences);
    await c.read(devicePreferencesProvider.future);
    final settings = c.read(plannerSettingsProvider);
    await settings.setHiddenCalendars({'Events/Work', 'Events/Family'});
    await settings.setHiddenTodoLists({'Home'});
    await settings.setShowDone(true);
    await settings.setCalendarView('week');
    await settings.setTodoView('upcoming');
    expect(await until(c, hiddenCalendarsProvider, (s) => s.isNotEmpty), {'Events/Work', 'Events/Family'});
    expect(await until(c, hiddenTodoListsProvider, (s) => s.isNotEmpty), {'Home'});
    expect(preferences.saved, {
      'planner.hiddenCalendars': {
        'a': ['Events/Family', 'Events/Work'],
      },
      'planner.hiddenTodoLists': {
        'a': ['Home'],
      },
      'planner.showDone': true,
      'planner.calendarView': 'week',
      'planner.todoView': 'upcoming',
    });
    // Another vault's are its own; none hidden drops the vault's entry.
    final prefs = DevicePreferences(preferences.saved!);
    expect(prefs.get(hiddenCalendarsPreference)['b'], isNull);
    expect(
      prefs.withValue(hiddenCalendarsPreference, {'a': <String>{}}).json['planner.hiddenCalendars'],
      isEmpty,
    );
    expect(
      (prefs.get(showDonePreference), prefs.get(calendarViewPreference), prefs.get(todoViewPreference)),
      (true, 'week', 'upcoming'),
    );
  });

  test("the holidays: the device's region's, the countries picked (several), or none", () async {
    final (c, _) = await plannerVault({}, overrides: [deviceRegionProvider.overrideWithValue('IT')]);
    await c.read(devicePreferencesProvider.future);
    final italy = (await until(c, holidaysProvider, (v) => v.value?.isNotEmpty ?? false)).requireValue.single;
    expect((italy.id, italy.name), ('holidays:IT', 'Italy'));
    expect(italy.holidays.on(DateTime(2026, 12, 8))?.name, 'Immaculate Conception');
    expect(italy.holidays.on(DateTime(2026, 12, 9)), isNull);
    final settings = c.read(plannerSettingsProvider);
    await settings.setHolidays([
      (country: 'IT', region: null, color: 'red'),
      (country: 'AU', region: 'TAS', color: 'green'),
    ]);
    final two = (await until(c, holidaysProvider, (v) => v.value?.length == 2)).requireValue;
    expect(
      [for (final h in two) (h.id, h.name)],
      [('holidays:IT', 'Italy'), ('holidays:AU/TAS', 'Australia · Tasmania')],
    );
    expect(two.last.holidays.on(DateTime(2026, 3, 9))!.name, 'Eight Hours Day');
    expect(c.read(devicePreferencesProvider).requireValue.json['planner.holidays'], [
      {'country': 'IT', 'color': 'red'},
      {'country': 'AU', 'region': 'TAS', 'color': 'green'},
    ]);
    await settings.setHolidays([]);
    expect((await until(c, holidaysProvider, (v) => v.value?.isEmpty ?? false)).requireValue, isEmpty);
    // Back to the device's region's.
    await settings.setHolidays(null);
    expect(await until(c, holidayPicksProvider, (p) => p.isNotEmpty), [
      (country: 'IT', region: null, color: null),
    ]);
    expect(c.read(devicePreferencesProvider).requireValue.json.containsKey('holidays'), isFalse);
  });

  test('another preference saved tells the hidden calendars and the holidays nothing', () async {
    final (c, _) = await plannerVault({}, overrides: [deviceRegionProvider.overrideWithValue('IT')]);
    await c.read(devicePreferencesProvider.future);
    final settings = c.read(plannerSettingsProvider);
    await settings.setHiddenCalendars({'Events/Work'});
    await settings.setHolidays([(country: 'IT', region: null, color: 'red')]);
    await until(c, hiddenCalendarsProvider, (s) => s.isNotEmpty);
    await until(c, holidayPicksProvider, (p) => p.single.color == 'red');
    var told = 0;
    c
      ..listen(hiddenCalendarsProvider, (_, _) => told++)
      ..listen(holidayPicksProvider, (_, _) => told++);
    await settings.setShowDone(true);
    await pumpEventQueue();
    expect(c.read(hiddenCalendarsProvider), {'Events/Work'});
    expect(c.read(holidayPicksProvider), hasLength(1));
    expect(told, 0, reason: 'a new set or list of the same items is no change');
  });

  test('the one country versions before kept: read as the list, its keys gone', () {
    final before = DevicePreferences.saved({'holidayCountry': 'ES', 'holidayRegion': 'CT', 'showDone': true});
    expect(before.get(holidayPicksPreference), [(country: 'ES', region: 'CT', color: null)]);
    expect(before.json.keys, unorderedEquals(['planner.holidays', 'planner.showDone']));
    expect(DevicePreferences.saved({'holidayCountry': ''}).get(holidayPicksPreference), isEmpty);
    expect(const DevicePreferences().get(holidayPicksPreference), isNull);
    expect(before.withValue(holidayPicksPreference, [(country: 'FR', region: null, color: 'blue')]).json, {
      'planner.showDone': true,
      'planner.holidays': [
        {'country': 'FR', 'color': 'blue'},
      ],
    });
  });

  test('the holiday table is decoded off the UI isolate from the bundled asset', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final table = await c.read(holidayTableProvider.future);
    expect((table.firstYear, table.lastYear), (2000, 2060));
    expect(table.countries.length, greaterThan(200));
    expect(table.country('IT')!.name, 'Italy');
  });

  testWidgets('today moves on at midnight', (tester) async {
    var now = DateTime(2026, 11, 29, 23, 59, 58);
    final c = ProviderContainer(overrides: [clockProvider.overrideWithValue(() => now)]);
    addTearDown(c.dispose);
    expect(c.read(todayProvider), DateTime(2026, 11, 29));
    final sub = c.listen(todayProvider, (_, _) {});
    addTearDown(sub.close);
    now = DateTime(2026, 11, 30, 0, 0, 1);
    await tester.pump(const Duration(seconds: 2));
    expect(c.read(todayProvider), DateTime(2026, 11, 29)); // a second past midnight by the timer
    await tester.pump(const Duration(seconds: 2));
    expect(c.read(todayProvider), DateTime(2026, 11, 30));
  });
}
