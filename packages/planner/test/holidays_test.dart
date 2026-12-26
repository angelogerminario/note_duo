// The holiday table bundled with the app (generated from Python's `holidays`, not anyone's
// notes): read as the app reads it.
import 'dart:io';

import 'package:planner/planner.dart';
import 'package:test/test.dart';

void main() {
  final table = HolidayTable.decode(File('../../app/assets/holidays.txt.gz').readAsBytesSync());

  List<String> names(HolidaysOf? h, int year) => [
    for (final x in h!.inYear(year)) '${isoDay(x.day)} ${x.name}',
  ];

  test('every country, from 2000 to 2060', () {
    expect(table.countries.length, greaterThanOrEqualTo(240));
    expect((table.firstYear, table.lastYear), (2000, 2060));
    expect(table.country('it')!.name, 'Italy');
    expect(table.country('IT')!.regions['RM'], 'Roma');
    expect(table.holidaysOf('XX'), isNull);
  });

  test("Italy's year, its names in Italian; Rome's patrons too", () {
    final italy = table.holidaysOf('IT')!;
    expect(names(italy, 2026), [
      "2026-01-01 New Year's Day",
      '2026-01-06 Epiphany',
      '2026-04-05 Easter Sunday',
      '2026-04-06 Easter Monday',
      '2026-04-25 Liberation Day',
      '2026-05-01 Labor Day',
      '2026-06-02 Republic Day',
      '2026-08-15 Assumption Of Mary Day',
      '2026-10-04 Saint Francis of Assisi, Patron Saint of Italy',
      "2026-11-01 All Saints' Day; National Unity Day",
      '2026-12-08 Immaculate Conception',
      '2026-12-25 Christmas Day',
      "2026-12-26 Saint Stephen's Day",
    ]);
    expect(italy.on(DateTime(2026, 12, 25))!.localName, 'Natale');
    expect(names(italy, 2025), isNot(contains('2025-10-04 Saint Francis of Assisi, Patron Saint of Italy')));
    final rome = table.holidaysOf('IT', region: 'RM')!;
    expect(rome.on(DateTime(2026, 6, 29))!.localName, 'Santi Pietro e Paolo');
    expect(italy.on(DateTime(2026, 6, 29)), isNull);
    expect(rome.between(DateTime(2026, 12, 1), DateTime(2027, 1, 6)).map((h) => isoDay(h.day)), [
      '2026-12-08', '2026-12-25', '2026-12-26', '2027-01-01', '2027-01-06', //
    ]);
  });

  test("a region without one of the country's: Tasmania's Boxing Day is on the Monday", () {
    final tas = table.holidaysOf('AU', region: 'TAS')!;
    expect(tas.on(DateTime(2026, 12, 26)), isNull);
    expect(tas.on(DateTime(2026, 12, 28))!.name, 'Boxing Day');
    expect(table.holidaysOf('AU')!.on(DateTime(2026, 12, 26))!.name, 'Boxing Day');
    expect(table.holidaysOf('US')!.on(DateTime(2026, 11, 26))!.name, 'Thanksgiving Day');
    expect(table.holidaysOf('US')!.on(DateTime(2026, 11, 26))!.localName, isNull);
  });

  test('a year the table has not: none', () {
    expect(table.holidaysOf('IT')!.inYear(2061), isEmpty);
  });
}
