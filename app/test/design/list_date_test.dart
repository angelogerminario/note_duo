import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/relative_time.dart';

void main() {
  final now = DateTime(2026, 11, 30, 15, 20); // a Monday

  test('today its time, then Yesterday, the weekday, the date, the year', () {
    expect(listDate(DateTime(2026, 11, 30, 9, 5), now), '09:05');
    expect(listDate(DateTime(2026, 11, 30, 21, 5), now, use24Hour: false), '9:05 PM');
    expect(listDate(DateTime(2026, 11, 29, 23, 59), now), 'Yesterday');
    expect(listDate(DateTime(2026, 11, 26), now), 'Thursday');
    expect(listDate(DateTime(2026, 11, 23), now), '23 Nov', reason: 'a week ago');
    expect(listDate(DateTime(2026, 1, 2), now), '2 Jan');
    expect(listDate(DateTime(2025, 12, 31), now), '31 Dec 2025');
  });

  test('a time from another device’s clock ahead of this one is today', () {
    expect(listDate(DateTime(2026, 12, 1, 8), now), '08:00');
  });
}
