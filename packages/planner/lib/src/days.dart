import 'dart:math' as math;

import 'package:obsidian_md/obsidian_md.dart' show LocalDate;

// Days and times as the calendar and the to-dos show them: local, no time zone (as Full
// Calendar's notes keep them), weeks starting on Monday.

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// Whole days from [a]'s to [b]'s (daylight saving left out).
int daysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

DateTime mondayOf(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// [d] moved [by] months, its day kept where the month has it (31 January + 1: 28 February).
DateTime monthAway(DateTime d, int by) {
  final last = DateTime(d.year, d.month + by + 1, 0).day;
  return DateTime(d.year, d.month + by, math.min(d.day, last));
}

/// Months from [a]'s to [b]'s.
int monthsBetween(DateTime a, DateTime b) => (b.year - a.year) * 12 + b.month - a.month;

String two(int n) => n.toString().padLeft(2, '0');

/// `09:30`.
String hhmm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';

/// `2026-11-28`.
String isoDay(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';

/// A day as the Tasks plugin writes it.
LocalDate localDateOf(DateTime d) => LocalDate(d.year, d.month, d.day);

DateTime dateOf(LocalDate d) => DateTime(d.year, d.month, d.day);

/// `2026-11-28` (a datetime's day too), or null.
DateTime? parseDay(String s) {
  final m = RegExp(r'^\s*(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  if (m == null) return null;
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  final day = DateTime(y, mo, d);
  return day.month == mo && day.day == d ? day : null;
}

/// A time of day as minutes from midnight: `09:30`, `9:30`, `09:30:00`, `9:30 am`, `9:30 PM`.
int? parseTime(String s) {
  final m = RegExp(r'^\s*(\d{1,2}):(\d{2})(?::\d{2})?\s*([aApP][mM])?\s*$').firstMatch(s);
  if (m == null) return null;
  var h = int.parse(m[1]!);
  final min = int.parse(m[2]!);
  if (m[3] case final ampm?) {
    if (h < 1 || h > 12) return null;
    h = h % 12 + (ampm.toLowerCase() == 'pm' ? 12 : 0);
  }
  if (h > 23 || min > 59) return null;
  return h * 60 + min;
}

const weekdayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];
const monthShort = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Friday 27 November" (the year when it isn't [thisYear]).
String longDay(DateTime d, {int? thisYear}) =>
    '${weekdayNames[d.weekday - 1]} ${d.day} ${monthNames[d.month - 1]}'
    '${thisYear != null && d.year != thisYear ? ' ${d.year}' : ''}';

/// "Fri 27 November 2026": a day in a field, said whole.
String fullDay(DateTime d) => '${weekdayShort[d.weekday - 1]} ${d.day} ${monthNames[d.month - 1]} ${d.year}';

/// "Fri 27 Nov".
String shortDay(DateTime d) => '${weekdayShort[d.weekday - 1]} ${d.day} ${monthShort[d.month - 1]}';

/// Today, Tomorrow, Yesterday, else null.
String? nearDay(DateTime d, DateTime today) => switch (daysBetween(today, d)) {
  0 => 'Today',
  1 => 'Tomorrow',
  -1 => 'Yesterday',
  _ => null,
};

/// A to-do's day said as near as it is: Today, Tomorrow, Yesterday, the weekday (`Fri`) within
/// the week ahead, else the date (`4 Dec`).
String dayWords(DateTime d, DateTime today) =>
    nearDay(d, today) ??
    switch (daysBetween(today, d)) {
      > 1 && < 7 => weekdayShort[d.weekday - 1],
      _ => '${d.day} ${monthShort[d.month - 1]}',
    };

/// A day's heading in Upcoming: Today, Tomorrow, the weekday within the week ahead, else
/// "Mon 8 Dec".
String dayTitle(DateTime d, DateTime today) => switch (daysBetween(today, d)) {
  0 => 'Today',
  1 => 'Tomorrow',
  > 1 && < 7 => weekdayNames[d.weekday - 1],
  _ => shortDay(d),
};

/// The reminders offered for an event with a time (minutes before).
const reminderChoices = [0, 5, 10, 15, 30, 60, 120, 1440];

/// "10 minutes before", "1 hour before", "1 day before", "At the start".
String reminderLabel(int minutes) => switch (minutes) {
  0 => 'At the start',
  < 60 => '$minutes minutes before',
  < 1440 when minutes % 60 != 0 => '${minutes ~/ 60} h ${minutes % 60} min before',
  60 => '1 hour before',
  < 1440 => '${minutes ~/ 60} hours before',
  1440 => '1 day before',
  _ => '${minutes ~/ 1440} days before',
};

/// An all-day event's reminder, in days before it: "On the day", "1 day before", "1 week before".
String dayReminderLabel(int days) => switch (days) {
  <= 0 => 'On the day',
  1 => '1 day before',
  7 => '1 week before',
  _ => '$days days before',
};

/// "1st", "2nd", "28th".
String ordinal(int d) =>
    '$d${d >= 11 && d <= 13 ? 'th' : switch (d % 10) {
            1 => 'st',
            2 => 'nd',
            3 => 'rd',
            _ => 'th',
          }}';
