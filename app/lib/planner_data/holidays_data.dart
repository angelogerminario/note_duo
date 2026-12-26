import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../services/services.dart';
import 'planner_settings.dart' show HolidayPick, holidayPicksPreference;

/// Every country's holidays, 2000–2060 (internal 910): Python's `holidays` exported once
/// (`scripts/holidays_export.py`), its MIT notice in `assets/holidays.LICENSE`.
const holidayTableAsset = 'assets/holidays.txt.gz';

/// Where the table is read from (tests give their own).
final holidayBundleProvider = Provider<AssetBundle>((ref) => rootBundle);

/// The holiday table, decoded off the UI isolate once (2.2 MB of text), when first needed.
final holidayTableProvider = FutureProvider<HolidayTable>((ref) async {
  final data = await ref.watch(holidayBundleProvider).load(holidayTableAsset);
  return _decodeInIsolate(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
}, retry: noRetry);

/// Top level: the closure takes only the bytes to the isolate.
Future<HolidayTable> _decodeInIsolate(Uint8List bytes) => Isolate.run(() => HolidayTable.decode(bytes));

/// The device's region (its locale's country, `IT` for `en_IT`); null when it has none.
final deviceRegionProvider = Provider<String?>((ref) => PlatformDispatcher.instance.locale.countryCode);

/// The countries whose holidays the calendar shows (internal 901; several, internal 1008):
/// those picked on this device, else the device's region's national ones.
final holidayPicksProvider = Provider.autoDispose<List<HolidayPick>>((ref) {
  final picked = ref.watch(holidayPicksPreference.provider);
  return picked ??
      switch (ref.watch(deviceRegionProvider)) {
        final code? => [(country: code, region: null, color: null)],
        null => const [],
      };
});

/// One country's holidays as a calendar: its [holidayCalendarId], its name ("Italy",
/// "Spain · Catalonia"), its pick, its holidays.
typedef HolidayCalendar = ({String id, String name, HolidayPick pick, HolidaysOf holidays});

/// The calendar id of [pick]'s holidays: `holidays:IT`, `holidays:ES/CT`.
String holidayCalendarId(HolidayPick pick) =>
    'holidays:${pick.country.toUpperCase()}${pick.region == null ? '' : '/${pick.region}'}';

/// [country]'s region [code]'s name (its code when the table has none).
String regionName(HolidayCountry country, String code) => switch (country.regions[code]) {
  final name? when name.isNotEmpty => name,
  _ => code,
};

/// The holidays of [holidayPicksProvider]'s countries, in their order (a country the table
/// hasn't left out); none picked: none, the table not even read.
final holidaysProvider = FutureProvider.autoDispose<List<HolidayCalendar>>((ref) async {
  final picks = ref.watch(holidayPicksProvider);
  if (picks.isEmpty) return const [];
  final table = await ref.watch(holidayTableProvider.future);
  return [
    for (final p in picks)
      if ((table.country(p.country), table.holidaysOf(p.country, region: p.region)) case (
        final country?,
        final holidays?,
      ))
        (
          id: holidayCalendarId(p),
          name: switch (p.region) {
            null => country.name,
            // A region the table names by its code only is named so.
            final code => '${country.name} · ${regionName(country, code)}',
          },
          pick: p,
          holidays: holidays,
        ),
  ];
}, retry: noRetry);
