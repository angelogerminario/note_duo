// The Calendar screen's tests: the whole app on a vault of mock files (planner's
// `mockPlannerFiles`: To-do.md, five calendars' event notes), on Monday 30 November 2026, 10:00.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/calendar/cal_state.dart';
import 'package:note_duo/features/calendar/calendar_data.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:note_duo/platform/notifications.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/workspace_screen.dart';
import 'package:planner/mock_planner.dart';
import 'package:planner/planner.dart';
import 'package:vault/vault.dart' show VaultPath;

import '../../shell/support.dart';

final now = DateTime(2026, 11, 30, 10); // a Monday
final today = DateTime(2026, 11, 30);

/// A day at the end of its week: Friday 27 November 2026, 10:00.
final busyDay = DateTime(2026, 11, 27, 10);

/// An iPhone 17 Pro's window, and an iPad's.
const phone = Size(402, 874), wide = Size(1180, 820);

/// The table, read once for every file an engine runs (it is decoded in an isolate in the app).
final HolidayTable holidayTable = HolidayTable.decode(File('assets/holidays.txt.gz').readAsBytesSync());

/// Reads it before the tests, outside their fake time.
void loadHolidays() => setUpAll(() => holidayTable);

ProviderContainer container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(WorkspaceScreen, skipOffstage: false)));

CalState calState(WidgetTester tester) => container(tester).read(calStateProvider);

/// A note's text as the vault has it now; null when it's gone.
Future<String?> noteText(WidgetTester tester, String path) async {
  final vault = sessionOf(tester).vault;
  return await vault.exists(VaultPath(path)) ? vault.readText(VaultPath(path)) : null;
}

/// The app on the Calendar screen with [files] (the mock vault and To-do.md by default) at
/// [at] ([now] by default), the device on 24-hour time or not.
Future<MemoryPreferencesStore> pumpCalendar(
  WidgetTester tester, {
  DateTime? at,
  Size size = phone,
  Map<String, String>? files,
  Map<String, Object?> preferences = const {},
  String? region,
  bool use24Hour = true,
  Notifications notifications = const NoNotifications(),
  List<Override> overrides = const [],
  bool calendarsOpen = true,
  FakeVaultHost? host,
}) async {
  tester.platformDispatcher.alwaysUse24HourFormatTestValue = use24Hour;
  addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
  final store = MemoryPreferencesStore({
    'screen': 'calendar',
    // The wide sidebar's Calendars, folded until opened once.
    if (calendarsOpen) 'sidebar.folded': ['calendar-all-open'],
    ...preferences,
  });
  await pumpNoteDuo(
    tester,
    host ?? await hostWith(files ?? mockPlannerFiles(dayOnly(at ?? now))),
    alphaOpen(),
    size: size,
    preferences: store,
    notifications: notifications,
    overrides: [
      clockProvider.overrideWithValue(() => at ?? now),
      deviceRegionProvider.overrideWithValue(region),
      if (region != null) holidayTableProvider.overrideWith((ref) async => holidayTable),
      ...overrides,
    ],
  );
  await settle(tester);
  return store;
}

/// 600 ms: a view, a sheet or a menu is in (kalender's clock keeps `pumpAndSettle` going).
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump();
}

Finder key(String k) => find.byKey(Key(k));

/// A tap where [finder] is, no scroll first (in the month a scroll would turn its page).
Future<void> press(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await settle(tester);
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

Finder field(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(EditableText));

/// [text] typed into the field [key].
Future<void> type(WidgetTester tester, String key, String text) async {
  await tester.enterText(field(key), text);
  await tester.pump();
}

Finder inSide(Finder f) => find.descendant(of: key('calendar-side'), matching: f);

/// The sidebar scrolled until [f] (in it) is in view: its sections are slivers, built as they
/// come into view. Near the end, the jump can pass the end as the slivers' estimated length
/// is corrected: [settle] lets it spring back.
Future<void> sideTo(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(
    inSide(f),
    120,
    scrollable: find.descendant(of: key('side-sections'), matching: find.byType(Scrollable)).first,
  );
  await settle(tester);
}

Finder inPage(Finder f) => find.descendant(of: key('calendar-screen'), matching: f);

/// The app's fonts, so words have their real width (the test font's are about twice as wide).
Future<void> loadFonts() async {
  final manifest = json.decode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(entry['family'] as String);
    for (final font in (entry['fonts'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(Uri.decodeFull(font['asset'] as String)));
    }
    await loader.load();
  }
}

/// A forui popover's fade outlasts [settle].
Future<void> closed(WidgetTester tester) => tester.pump(const Duration(milliseconds: 500));

/// [n] frames' time (16 ms each), drawn three at a time: a spring's ticker starts on the frame
/// after it is set, and it moves by the time gone, not by the frames drawn (fewer frames, the same
/// motion: a third of the test's time).
Future<void> frames(WidgetTester tester, int n) async {
  await tester.pump(const Duration(milliseconds: 16));
  for (var left = n - 1; left > 0; left -= 3) {
    await tester.pump(Duration(milliseconds: 16 * (left < 3 ? left : 3)));
  }
}
