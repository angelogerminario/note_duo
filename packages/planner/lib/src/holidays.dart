import 'dart:convert' show utf8;
import 'dart:io' show gzip;

import 'days.dart';
import 'event.dart';

// Every country's public holidays (internal 895): a table exported from Python's `holidays`
// library (MIT; `scripts/holidays_export.py`, its layout there), bundled with the app as
// `assets/holidays.txt.gz`. A country is read from it when it is first asked for.

/// A public holiday.
final class Holiday {
  const Holiday(this.day, this.name, [this.localName]);

  final DateTime day;

  /// Its English name.
  final String name;

  /// Its name in the country's language, when it differs.
  final String? localName;

  @override
  bool operator ==(Object other) =>
      other is Holiday && other.day == day && other.name == name && other.localName == localName;

  @override
  int get hashCode => Object.hash(day, name, localName);

  @override
  String toString() => '${isoDay(day)} $name';
}

/// [holiday] as an all-day event of the holiday calendar [calendar] (read-only).
CalEvent holidayEvent(String calendar, Holiday holiday) => CalEvent(
  id: '$calendar:${isoDay(holiday.day)}',
  calendar: calendar,
  title: holiday.name,
  start: holiday.day,
  end: holiday.day,
  allDay: true,
  notes: holiday.localName,
);

/// A country of the table: its code (ISO 3166-1 alpha-2), English name, language of its local
/// names, and its regions with holidays of their own (code → name).
final class HolidayCountry {
  const HolidayCountry(this.code, this.name, this.language, this.regions);

  final String code, name, language;
  final Map<String, String> regions;
}

/// The table: its countries, each country's holidays (a region's with [holidaysOf]).
final class HolidayTable {
  HolidayTable._(this.version, this.firstYear, this.lastYear, this._lines, this._blocks, this.countries);

  /// The table's text (UTF-8, as the export writes it).
  factory HolidayTable.parse(String text) {
    final lines = text.split('\n');
    final head = lines.first.split(' ');
    if (head.length < 3 || head[0] != 'holidays') throw const FormatException('not a holiday table');
    final years = head[2].split('-');
    final blocks = <String, (int, int)>{};
    final countries = <HolidayCountry>[];
    String? code;
    var from = 0;
    String name = '', language = '';
    var regions = <String, String>{};
    void close(int to) {
      if (code == null) return;
      blocks[code] = (from, to);
      countries.add(HolidayCountry(code, name, language, regions));
    }

    for (var i = 1; i < lines.length; i++) {
      final l = lines[i];
      if (l.startsWith('C ')) {
        close(i);
        final bar = l.lastIndexOf('|');
        final rest = l.substring(2, bar < 0 ? l.length : bar);
        final space = rest.indexOf(' ');
        code = space < 0 ? rest : rest.substring(0, space);
        name = space < 0 ? rest : rest.substring(space + 1);
        language = bar < 0 ? '' : l.substring(bar + 1);
        regions = {};
        from = i + 1;
      } else if (l.startsWith('S ')) {
        final space = l.indexOf(' ', 2);
        regions[space < 0 ? l.substring(2) : l.substring(2, space)] = space < 0 ? '' : l.substring(space + 1);
      }
    }
    close(lines.length);
    return HolidayTable._(head[1], int.parse(years[0]), int.parse(years[1]), lines, blocks, countries);
  }

  /// The table as the app bundles it (gzip).
  factory HolidayTable.decode(List<int> gzipped) => HolidayTable.parse(utf8.decode(gzip.decode(gzipped)));

  /// The `holidays` release it was exported from.
  final String version;

  /// The years it holds.
  final int firstYear, lastYear;

  final List<String> _lines;
  final Map<String, (int, int)> _blocks;
  final List<HolidayCountry> countries;
  final _read = <String, _Country>{};

  HolidayCountry? country(String code) => countries.where((c) => c.code == code.toUpperCase()).firstOrNull;

  /// [code]'s holidays (with its [region]'s when it has its own), or null when the table
  /// hasn't the country.
  HolidaysOf? holidaysOf(String code, {String? region}) {
    final c = _countryOf(code.toUpperCase());
    if (c == null) return null;
    final r = region == null ? null : c.regions[region.toUpperCase()];
    return HolidaysOf._(c.national, r, c.names);
  }

  _Country? _countryOf(String code) {
    if (_read[code] case final c?) return c;
    final block = _blocks[code];
    if (block == null) return null;
    final names = <(String, String?)>[];
    final national = <int, Map<int, int>>{};
    final regions = <String, _Region>{};
    _Region? region;
    for (var i = block.$1; i < block.$2; i++) {
      final l = _lines[i];
      if (l.startsWith('N ')) {
        final bar = l.indexOf('|');
        names.add(bar < 0 ? (l.substring(2), null) : (l.substring(2, bar), l.substring(bar + 1)));
      } else if (l.startsWith('S ')) {
        final space = l.indexOf(' ', 2);
        region = regions[space < 0 ? l.substring(2) : l.substring(2, space)] = _Region();
      } else if (l.startsWith('Y ')) {
        final parts = l.split(' ');
        final year = int.parse(parts[1]);
        final days = <int, int>{};
        var at = 0;
        for (final p in parts.skip(2)) {
          final dot = p.indexOf('.');
          at += int.parse(p.substring(0, dot));
          days[at] = int.parse(p.substring(dot + 1));
        }
        (region == null ? national : region.added)[year] = days;
      } else if (l.startsWith('R ') && region != null) {
        final parts = l.split(' ');
        final gone = region.removed[int.parse(parts[1])] = <int>{};
        var at = 0;
        for (final p in parts.skip(2)) {
          at += int.parse(p);
          gone.add(at);
        }
      }
    }
    return _read[code] = _Country(names, national, regions);
  }
}

/// A country's (or one of its regions') holidays.
final class HolidaysOf {
  HolidaysOf._(this._national, this._region, this._names);

  final Map<int, Map<int, int>> _national;
  final _Region? _region;
  final List<(String, String?)> _names;
  final _years = <int, List<Holiday>>{};

  /// Its holidays in [year], by day (none for a year the table hasn't).
  List<Holiday> inYear(int year) => _years[year] ??= () {
    final days = {...?_national[year]};
    if (_region case final r?) {
      days.removeWhere((d, _) => r.removed[year]?.contains(d) ?? false);
      days.addAll(r.added[year] ?? const {});
    }
    final first = DateTime(year);
    return [
      for (final d in days.keys.toList()..sort())
        Holiday(addDays(first, d), _names[days[d]!].$1, _names[days[d]!].$2),
    ];
  }();

  /// Its holiday on [day], or null.
  Holiday? on(DateTime day) => inYear(day.year).where((h) => sameDay(h.day, day)).firstOrNull;

  /// Its holidays from [from] to [to], both included.
  List<Holiday> between(DateTime from, DateTime to) => [
    for (var y = from.year; y <= to.year; y++)
      for (final h in inYear(y))
        if (!h.day.isBefore(dayOnly(from)) && !h.day.isAfter(dayOnly(to))) h,
  ];
}

final class _Country {
  _Country(this.names, this.national, this.regions);

  final List<(String, String?)> names;
  final Map<int, Map<int, int>> national;
  final Map<String, _Region> regions;
}

final class _Region {
  final added = <int, Map<int, int>>{};
  final removed = <int, Set<int>>{};
}
