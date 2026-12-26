import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'cal_manage.dart';
import 'cal_state.dart';

// The holidays' countries and regions picked from the holiday table (internal 1007): the
// command dialog's search over its rows, as the quick switcher's (no package: the table is
// ours, and a country picker's list would be another's).

/// Adds a country's holidays (the Holidays section's +): a search over the table's countries,
/// the device's own first, those shown already checked; one with regions asks which next.
Future<void> pickHolidayCountry(BuildContext context, WidgetRef ref, CalBook state) async {
  final table = await ref.read(holidayTableProvider.future);
  if (!context.mounted) return;
  final here = ref.read(deviceRegionProvider)?.toUpperCase();
  final shown = {for (final p in state.holidayPicks) p.country.toUpperCase()};
  int first(HolidayCountry c) => c.code == here ? 0 : 1;
  final countries = [...table.countries]
    ..sort(
      (a, b) => switch (first(a).compareTo(first(b))) {
        0 => a.name.compareTo(b.name),
        final order => order,
      },
    );
  void picked(HolidayCountry c) {
    if (c.regions.isEmpty) {
      state.addHolidays(c.code);
    } else {
      pickHolidayRegion(context, c, onPick: (region) => state.addHolidays(c.code, region: region));
    }
  }

  Stream<List<CommandGroup>> results(String query) {
    final q = query.trim().toLowerCase();
    return Stream.value([
      (
        label: null,
        entries: [
          for (final c in countries)
            if (q.isEmpty || c.name.toLowerCase().contains(q) || c.code.toLowerCase() == q)
              CommandEntry(
                key: Key('country-${c.code}'),
                icon: shown.contains(c.code) ? FLucideIcons.check : AppIcons.flag,
                title: Text(c.name),
                subtitle: c.regions.isEmpty ? null : Text('${c.regions.length} regions'),
                details: Text(c.code),
                onPress: () => picked(c),
              ),
        ],
      ),
    ]);
  }

  await showCommandDialog(
    context: context,
    title: 'Holidays',
    hint: 'Find a country',
    results: results,
    empty: 'No country by that name',
  );
}

/// Picks one of [country]'s regions (null: its national holidays only), [current] checked
/// when there is one.
Future<void> pickHolidayRegion(
  BuildContext context,
  HolidayCountry country, {
  ({String? region})? current,
  required void Function(String? region) onPick,
}) async {
  if (!context.mounted) return;
  final regions = [for (final code in country.regions.keys) (code: code, name: regionName(country, code))]
    ..sort((a, b) => a.name.compareTo(b.name));
  IconData mark(String? region, IconData otherwise) =>
      current != null && current.region == region ? FLucideIcons.check : otherwise;
  Stream<List<CommandGroup>> results(String query) {
    final q = query.trim().toLowerCase();
    return Stream.value([
      (
        label: null,
        entries: [
          if (q.isEmpty)
            CommandEntry(
              key: const Key('region-none'),
              icon: mark(null, AppIcons.flag),
              title: const Text('National holidays'),
              subtitle: Text('All of ${country.name}'),
              onPress: () => onPick(null),
            ),
          for (final r in regions)
            if (q.isEmpty || r.name.toLowerCase().contains(q) || r.code.toLowerCase() == q)
              CommandEntry(
                key: Key('region-${r.code}'),
                icon: mark(r.code, FLucideIcons.mapPin),
                title: Text(r.name),
                details: r.name == r.code ? null : Text(r.code),
                onPress: () => onPick(r.code),
              ),
        ],
      ),
    ]);
  }

  await showCommandDialog(
    context: context,
    title: country.name,
    hint: 'Find a region of ${country.name}',
    results: results,
  );
}
